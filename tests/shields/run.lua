-- Run with lua5.1 tests/shields/run.lua from the game root.
local frame, strength, count, uploads = 0, nil, nil, 0
local enabled = true
local function noop() end
local function identity(v) return v end
local env = setmetatable({
    gadget = {}, gadgetHandler = {IsSyncedCode = function() return true end},
    SendToUnsynced = function(_, _, _, _, _, _, value) strength = value end,
    Spring = {
        GetGameFrame = function() return frame end,
        GetFrameTimeOffset = function() return 0 end,
        GetCameraPosition = function() return 0, 400, 0 end,
        GetUnitShieldState = function() return enabled, 2500 end,
        IsUnitSelected = function() error("Shield rendering must ignore selection") end,
        GetProjectileDamages = function(id, armor) assert(armor == 0) return id end,
        GetUnitWeaponDamages = function(id, slot, armor)
            assert(id == 13 and slot == 2 and armor == 0)
            return 100
        end,
    },
    Game = {mapSizeX = 4096, mapSizeZ = 4096},
    GL = {COLOR_BUFFER_BIT = 1, DEPTH_BUFFER_BIT = 2, POLYGON_BIT = 4},
    gl = setmetatable({
        CreateShader = identity,
        GetNumber = function() error("A single shield should not need an overlap buffer") end,
        GetUniformLocation = function(_, name) return name end,
        Uniform = function(name, _, n) if name == "pulseState" then count = n end end,
        UniformMatrix = function(name, ...)
            assert(name == "impacts" and select("#", ...) == 16)
            uploads = uploads + 1
        end,
    }, {__index = function() return noop end}),
}, {__index = _G})

setfenv(assert(loadfile("luarules/gadgets/lups_shield.lua")), env)()
local function contact(id, x)
    strength = nil
    assert(env.gadget:ShieldPreDamaged(id, 1, 1, 2, true, 2, 13, 0, 0, 0, x, 0, 0) == false)
    return strength
end
assert(contact(10, 0) == nil)
assert(contact(10, 1) == 0.3 and contact(1000, 1) == 1)
assert(contact(-1, 1) == 0.5)

local dome = setfenv(assert(loadfile("lups/particleclasses/shielddome.lua")), env)()
dome.Initialize()
local fx = dome.Create({unit = 2, x = 0, y = 0, z = 0, size = 250,
    shieldCapacity = 2500, colormap1 = {{0,1,0}, {1,0,0}}})
local function draw(t, expected)
    frame, count, uploads = t, nil, 0
    dome.BeginDraw()
    fx:Draw()
    dome.EndDraw()
    assert(count == expected and uploads == (expected == 0 and 0 or 1))
end
enabled = false
dome.BeginDraw()
fx:Draw()
dome.EndDraw()
assert(count == nil, "Disabled shields should be invisible")
enabled = true
draw(0, 0)
fx:AddImpact(1, 250, 0, 0, 1)
fx:AddImpact(2, 250, 1, 0, 1)
draw(2, 1) -- Consecutive repulsion ticks share one wave.
fx:AddImpact(3, -250, 0, 0, 1)
fx:AddImpact(4, 0, 250, 0, 1)
fx:AddImpact(5, 0, 0, 250, 1)
draw(5, 4)
draw(16, 3)
draw(20, 0)

local slots = {unpack(fx.hits)}
for t = 21, 320 do
    for i = 1, 40 do
        fx:AddImpact(t, 250 * math.cos(i), 0, 250 * math.sin(i), 1)
    end
    draw(t, 4)
end
assert(#fx.hits == 4)
for i = 1, 4 do assert(fx.hits[i] == slots[i]) end
draw(335, 0)
print("Shield impact tests passed")
