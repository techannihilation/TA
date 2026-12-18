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
build, defID, shield = 1, 2, 100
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
local current, reclaim, zero = 1, 1, false
local health = {[1] = 100, [2] = 50, [3] = 70, [4] = 100}
env.widget, env.GL = {}, {POINTS=0, QUADS=7}
env.FeatureDefs = {{name="wreck", destructable=true, drawTypeString="model", height=5}}
env.gl.CreateShader = function(data) return data.geometry and 1 or 2 end
env.gl.CreateList = function() return 1 end
env.gl.UseShader = function(id) current = id end
env.gl.BeginEnd = function(mode, emit)
    if mode == env.GL.POINTS then
        assert(current == 1)
        batches = batches + 1
        emit()
    end
end
env.gl.Vertex = function(x, y, z, progress)
    assert(y == terrain + 26)
    points[x] = progress
end
env.Spring.GetCameraPosition = function() return 0, camera, 0 end
env.Spring.GetSmoothMeshHeight = function() return terrain end
env.Spring.GetVisibleUnits = function()
    scans = scans + 1
    return {1,2,3,4}
end
env.Spring.GetUnitDefID = function() return 1 end
env.Spring.GetUnitHealth = function(id)
    reads = reads + 1
    return health[id], 100, 0, 0, 1
end
env.Spring.GetUnitViewPosition = function(id)
    if id == 2 and zero then return nil end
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
render()
assert(batches == 2 and points[12] == 0.5 and points[13] == 0.7)
assert(reads == 4 and featureReads == 1, "same-tick health or wreck state read twice")
zero = true
render()
assert(not points[12] and points[13] == 0.7, "lost visibility left a stale point")
zero, camera = false, terrain+100
render()
assert(not next(points) and labels["50%"] and labels["70%"], "zoom did not restore labels")
tick, reclaim = tick+1, 0.75
health[1], health[2], health[3] = 20, 100, 100
render()
assert(labels["20%"] and labels.reclaim and not labels["50%"], "stale health or reclaim data")
camera = terrain+900
render()
assert(points[11] == 0.2 and not points[12], "candidate slot reused stale progress")
widget:Shutdown()
print("Health bar batch, camera and feature checks passed")
