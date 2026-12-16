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
