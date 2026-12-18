-- Run with lua5.1 tests/hud/jumpjets.lua from the game root.
local jump, move, speed = 38521, 10, 38825
local active, target, shift, queue = nil, "ground", false, {}
local selections, reads, circles = 0, 0, 0
local origin, tint, peak
local env = setmetatable({
    widget = {}, CMD = {MOVE = move}, GL = {LINE_STRIP = 3},
    UnitDefNames = {armjugg = {id = 1}},
    VFS = {Include = function() return {armjugg = {height = 200, range = 400}} end},
    Spring = {
        GetActiveCommand = function() return 1, active end,
        GetMouseState = function() return 0, 0 end,
        TraceScreenRay = function() return target, {400, 50, 0} end,
        GetModKeyState = function() return false, false, false, shift end,
        GetSelectedUnits = function() selections = selections + 1 return {2, 1} end,
        GetUnitDefID = function(id) return id end,
        GetUnitPosition = function(id) assert(id == 1) return 0, 10, 0 end,
        GetUnitCurrentCommand = function(id, index)
            assert(id == 1 and index < 0 and shift)
            reads = reads + 1
            local command = queue[#queue + index + 1]
            if command then return unpack(command) end
        end,
    },
    gl = {
        Color = function(r, g) tint = r < g and "green" or "red" end,
        DrawGroundCircle = function(x, y, z, range)
            assert(range == 400)
            circles, origin, peak = circles + 1, x, 0
        end,
        BeginEnd = function(mode, draw, ...) assert(mode == 3) draw(...) end,
        Vertex = function(x, y, z) peak = math.max(peak, y) end,
        LineStipple = function() end,
    },
}, {__index = _G})
setfenv(assert(loadfile("luaui/widgets/gui_jumpjets.lua")), env)()
local widget = env.widget
assert(not widget.UnitCmdDone and not widget.CommandNotify and not widget.UnitDestroyed)
widget:DrawWorld()
active, target = jump, "unit"
widget:DrawWorld()
assert(selections == 0, "selection scanned without a ground preview")

target, queue = "ground", {{move, 0, 1, 100, 50, 0}}
widget:DrawWorld()
assert(reads == 0 and circles == 1 and origin == 0 and tint == "red", "unqueued jump at range limit")
shift = true
widget:DrawWorld()
assert(reads == 1 and circles == 2 and origin == 100 and tint == "green")
assert(math.abs(peak - 250) < 0.001, "jump height changed")
queue = {{move}, {jump, 0, 2, 120, 25, 30}, {speed}, {speed}}
widget:DrawWorld()
assert(reads == 4 and circles == 3 and origin == 120, "stop at the last destination")
queue = {{move}, {20}}
widget:DrawWorld()
assert(circles == 3, "unsupported tail command must suppress the preview")
for _, orders in ipairs({{}, {{speed}}}) do
    queue = orders
    widget:DrawWorld()
    assert(origin == 0, "missing destination must use unit position")
end
assert(circles == 5)
print("Jump preview queue and range checks passed")
