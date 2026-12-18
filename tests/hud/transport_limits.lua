-- Run with lua5.1 tests/hud/transport_limits.lua from the game root.
local command, selected, passengers = nil, {}, {}
local selections, scans, loads, circles = 0, 0, 0, 0
local ids = {[2] = 1, [9] = 1, [10] = 2, [11] = 3, [12] = 4, [13] = 5}
local env = setmetatable({
    widget = {}, CMD = {LOAD_UNITS = 75},
    UnitDefs = {
        {transportSize = 2, transportMass = 100, transportCapacity = 1, mass = 75, xsize = 2},
        {mass = 100, xsize = 4}, {mass = 101, xsize = 4},
        {mass = 10, xsize = 6}, {mass = 10, xsize = 2, cantBeTransported = true},
    },
    Spring = {
        GetActiveCommand = function() return nil, command end,
        GetSelectedUnits = function() selections = selections + 1 return selected end,
        GetUnitDefID = function(id) return ids[id] end,
        GetUnitIsTransporting = function(id)
            assert(id == 2)
            loads = loads + 1
            return passengers
        end,
        GetVisibleUnits = function(team, radius, icons)
            assert(team == -1 and radius == nil and icons == false)
            scans = scans + 1
            return {2, 10, 11, 12, 13, 14}
        end,
        GetUnitBasePosition = function(id) assert(id == 10) return 20, 40, 60 end,
    },
    gl = {
        LineWidth = function() end, Color = function() end,
        DrawGroundCircle = function(x, y, z, radius)
            assert(x == 20 and y == 40 and z == 60 and radius == 48)
            circles = circles + 1
        end,
    },
}, {__index = _G})
setfenv(assert(loadfile("luaui/widgets/gui_transport_weight_limit.lua")), env)()
local widget = env.widget
widget:Initialize()
local function frame(n)
    widget:GameFrame(n)
    widget:DrawWorldPreUnit()
end
for i = 1, 1500 do selected[i] = i end
frame(1)
assert(selections == 0 and scans == 0, "selection scanned outside Load")
command, selected = 75, {10, 2}
frame(3)
frame(4)
assert(circles == 2 and loads == 1 and scans == 1, "expected one scan and one cargo query")
selected = {10}
frame(5)
selected = {2, 9}
frame(7)
assert(circles == 2 and loads == 1, "stale or ambiguous transport")
selected, passengers = {2}, {10}
frame(9)
assert(loads == 2 and scans == 1 and circles == 2, "full transport scanned visible units")
passengers = {}
frame(11)
command = nil
frame(13)
assert(circles == 3 and selections == 5, "highlights survived Load")
print("Transport load limit checks passed")
