-- Run with lua5.1 tests/hud/healthbars.lua from the game root.
local function noop() end
local function stub(methods)
    return setmetatable(methods, {__index = function() return noop end})
end
local tick, reads, positions = 1, 0, 0
local hp, build, distance, capture, shield = 100, 1, 0, 0, 200
local defID, labels = 1, {}
local env = setmetatable({
    WG = {unitInUpgrade = {}}, widget = {}, widgetHandler = stub({}),
    UnitDefs = {
        {weapons = {}, customParams = {}, height = 12},
        {weapons = {}, customParams = {}, height = 12, shieldWeaponDef = 1},
    },
    WeaponDefs = {{shieldPower = 200}}, FeatureDefs = {},
    GL = {}, gl = stub({CreateShader = false, Text = function(text) labels[text] = true end}),
    Spring = stub({
        GetModOptions = function() return {} end,
        GetGameFrame = function() return tick end,
        GetCameraPosition = function() return 0, 100, 0 end,
        GetSmoothMeshHeight = function() return 0 end,
        GetVisibleUnits = function() return {42} end,
        GetVisibleFeatures = function() return {} end,
        GetUnitDefID = function() return defID end,
        GetUnitViewPosition = function()
            positions = positions + 1
            return distance, 10, 0
        end,
        GetUnitHealth = function()
            reads = reads + 1
            return hp, 100, 0, capture, build
        end,
        GetUnitShieldState = function() return true, shield end,
    }),
}, {__index = _G})
setfenv(assert(loadfile('luaui/widgets/unit_healthbars.lua')), env)()
local widget = env.widget
local function draw(nextFrame)
    if nextFrame then tick = tick + 1 end
    labels = {}
    widget:Update(reads == 0 and 0.05 or 0.001)
    widget:DrawWorld()
end
widget:Initialize()
for i = 1, 30 do draw() end
assert(reads == 1 and positions == 0, "repeated idle health or position queries")
hp, distance = 25, 3000
draw(true)
assert(not next(labels))
distance = 10
draw()
assert(labels.health and labels["25%"], "distance skip must not hide a newly visible bar")
draw()
assert(labels.health and positions == 3, "visible bar must follow movement between ticks")
hp = 100
draw(true)
assert(not next(labels), "healed unit retained its health bar")
capture = 0.1
draw(true)
assert(labels.capture)
capture, build = 0, 0.9
draw(true)
assert(labels.building)
-- The engine announces a new unit when it reuses an ID for a different type.
build, defID, shield = 1, 2, 100
widget:UnitCreated(42, defID, 0)
draw(true)
assert(labels.shield and labels["50%"], "missed a partially charged shield at full health")
shield = 200
draw(true)
assert(not next(labels))
widget:PlayerChanged()
shield = 50
draw()
assert(labels.shield and labels["25%"], "spectator view retained stale data")
print("Health bar frame reuse passed")

-- Exercise the point batch with a moving camera and mixed candidate slots.
local camera, terrain, offset = 3000, 0, 0
local batches, points, featureReads, scans = 0, {}, 0, 0
local current, reclaim = 1, 1
local health = {[1] = 100, [2] = 50, [3] = 70, [4] = 100}
env.widget, env.GL = {}, {POINTS=0, QUADS=7}
env.FeatureDefs = {{name="wreck", destructable=true, drawTypeString="model", height=5}}
env.gl.CreateShader = function(data)
    if not data.geometry then return 2 end
    assert(math.abs(data.uniformFloat.backgroundTop[4] - 0.9) < 1e-8)
    return 1
end
env.gl.CreateList = function() return 1 end
env.gl.UseShader = function(id) current = id end
local ids, data, uploads, deleted = {}, {}, 0, 0
-- Simple bars select a pre-rendered label by percentage in the shader.
local atlas, titles, atlasBuilds = {}, {}, 0
local bound, released, labelDistanceSq
local font = {descender=-0.2, Begin=noop, End=noop, SetTextColor=noop, GetTextWidth=function() return 1 end}
function font:Print(text, x, y)
    local cell = math.floor(y/8)*8 + math.floor(x/40)
    assert(y % 8 == 3.25)
    if text == "health" then
        assert(x % 40 == 32-1)
        titles[cell] = true
    else
        assert(x % 40 == 32-19)
        atlas[cell] = text
    end
end
env.gl.LoadFont = function() return font end
env.gl.CreateTexture = function() return atlas end
env.gl.RenderToTexture = function(texture, drawLabels)
    assert(texture == atlas)
    atlasBuilds = atlasBuilds + 1
    drawLabels()
end
env.gl.Texture = function(unit, texture) if unit == 0 then bound = texture end end
env.gl.DeleteTexture = function(texture) released = texture end
env.gl.GetUniformLocation = function(shader, name) return name end
env.gl.Uniform = function(name, value)
    if name == "labelDistanceSq" then labelDistanceSq = value end
end
env.gl.GetEngineModelUniformDataDef = function() return "buffer ModelUniformData { vec4 drawPos; };" end
local vbo = {}
function vbo:Define(size, layout)
    assert(size >= 2 and #layout == 3)
end
function vbo:InstanceDataFromUnitIDs(units, attr)
    assert(attr == 0)
    ids = {unpack(units)}
    uploads = uploads + 1
end
function vbo:Upload(values, attr, first, from, last)
    assert(first == 0 and from == 1 and last == #ids * (attr == 1 and 2 or 4))
    data[attr] = {unpack(values, from, last)}
end
local vao = {}
function vao:AttachVertexBuffer(buffer) assert(buffer == vbo) end
function vao:DrawArrays(mode, count)
    assert(mode == env.GL.POINTS and current == 1 and count == #ids)
    assert(bound == atlas, "missing label atlas during bar draw")
    batches = batches + 1
    for i, id in ipairs(ids) do
        local percent = data[2][4*i]
        assert(data[1][2*i-1] == 26 and percent == health[id], "incorrect bar height or label index")
        assert(atlas[percent] == percent.."%" and titles[percent], "wrong health label cell")
        points[offset+id] = data[1][2*i]
    end
end
function vao:Delete() deleted = deleted + 1 end
vbo.Delete = vao.Delete
env.gl.GetVBO = function() return vbo end
env.gl.GetVAO = function() return vao end
env.Spring.GetCameraPosition = function() return 0, camera, 0 end
env.Spring.GetSmoothMeshHeight = function() return terrain end
local visible = {1,2,3,4}
env.Spring.GetVisibleUnits = function()
    scans = scans + 1
    return visible
end
env.Spring.GetUnitDefID = function(id) if health[id] then return 1 end end
env.Spring.GetUnitHealth = function(id)
    reads = reads + 1
    if not health[id] then return nil end
    return health[id], 100, 0, 0, 1
end
env.Spring.GetUnitViewPosition = function(id)
    positions = positions + 1
    if not health[id] then return nil end
    return offset+id, terrain, 0
end
env.Spring.GetVisibleFeatures = function() return {5} end
env.Spring.GetFeatureDefID = function() return 1 end
env.Spring.GetFeaturePosition = function() return 10, terrain, 0 end
env.Spring.GetFeatureHealth = function()
    featureReads = featureReads + 1
    return 100, 100, 0
end
env.Spring.GetFeatureResources = function() return 0, 0, 0, 0, reclaim end
setfenv(assert(loadfile('luaui/widgets/unit_healthbars.lua')), env)()
widget = env.widget
widget:Initialize()
local function render(dt)
    points, labels = {}, {}
    widget:Update(dt or 0.001)
    widget:DrawWorld()
end
render(0.4)
assert(scans == 0 and batches == 0, "scanned while zoomed out")
terrain, reads = 2100, 0
render(0.4)
assert(scans == 1 and batches == 1 and reads == 4 and current == 0)
assert(points[2] == 0.5 and points[3] == 0.7 and not points[1])
offset = 10
local previousPositions = positions
render(0.05)
assert(batches == 2 and points[12] == 0.5 and points[13] == 0.7)
assert(uploads == 1 and positions == previousPositions, "repeated batch upload or position query")
assert(reads == 4 and featureReads == 1, "same-tick health or wreck state read twice")
visible, health[5] = {1,5,3,4}, 35
render(0.05)
assert(points[15] == 0.35 and not points[12], "same-size visibility change retained a stale bar")
visible = {1,2,3,4}
render(0.05)
assert(points[12] == 0.5 and not points[15], "previously visible unit retained its batch slot")
health[2] = nil
widget:UnitLeftLos(2)
render()
assert(not points[12] and points[13] == 0.7, "lost visibility left a stale point")
health[2], camera = 50, terrain+100
render()
assert(points[12] == 0.5 and points[13] == 0.7, "zoom did not restore the health bar batch")
assert(100^2 <= labelDistanceSq and labelDistanceSq < 900^2, "wrong shader label distance")
tick, reclaim = tick+1, 0.75
health[1], health[2], health[3] = 20, 100, 100
render()
assert(points[11] == 0.2 and labels.reclaim and not points[12], "stale health or reclaim data")
camera = terrain+900
render()
assert(points[11] == 0.2 and not points[12], "candidate slot reused stale progress")
health[1] = nil
widget:UnitDestroyed(1)
render()
assert(not next(points), "destroyed unit retained a bar")
assert(atlasBuilds == 1 and not bound, "label atlas was rebuilt or left bound")
widget:Shutdown()
assert(deleted == 2, "GPU buffers were not released")
assert(released == atlas, "label atlas was not released")
print("Health bar batch, camera and feature checks passed")
