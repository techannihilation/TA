-- Run with lua5.1 tests/hud/transporting.lua from the game root.
local frame, hidden, selected = 1, false, {10}
local cargo = {[10] = {20, 21, 22}, [11] = {}}
local defs = {[10] = 1, [11] = 1, [20] = 2, [21] = 2, [22] = 3}
local selections, reads, builds, live, draws = 0, 0, 0, 0, 0
local portraits, label
local function noop() end
local env = setmetatable({
    widget = {}, GL = {}, WG = {}, VFS = {},
    widgetHandler = {GetViewSizes = function() return 1920, 1080 end},
    UnitDefs = {{transportCapacity = 5, transportMass = 100}, {transportCapacity = 0}, {}},
    Spring = {
        GetGameFrame = function() return frame end,
        GetConfigFloat = function(_, default) return default end,
        IsGUIHidden = function() return hidden end,
        GetSelectedUnitsCount = function() return #selected end,
        GetSelectedUnits = function() selections = selections + 1 return selected end,
        GetUnitDefID = function(id) return defs[id] end,
        GetUnitIsTransporting = function(id) reads = reads + 1 return cargo[id] end,
    },
    gl = {
        TextureInfo = noop, TexRect = noop, Rect = noop, Color = noop,
        Texture = function(path)
            if path then portraits[#portraits + 1] = path end
            return true
        end,
        GetTextWidth = function() return 1 end,
        Text = function(count) label = count end,
        CreateList = function(fn)
            portraits, label = {}, nil
            fn()
            builds, live = builds + 1, live + 1
            return builds
        end,
        DeleteList = function() live = live - 1 end,
        CallList = function(id) assert(live == 1 and id == builds) draws = draws + 1 end,
    },
}, {__index = _G})
env.VFS.Include = function()
    return setfenv(assert(loadfile('luaui/widgets/Include/Classic.lua')), env)()
end
setfenv(assert(loadfile("luaui/widgets/gui_transporting.lua")), env)()
local widget = env.widget
local function draw()
    local before = draws
    widget:DrawScreen()
    return draws > before
end

widget:Initialize()
for i = 1, 60 do assert(draw()) end
assert(selections == 1 and reads == 1 and builds == 1, "repeated cargo scan")
assert(table.concat(portraits) == "#2#3" and label == "2")
cargo[10], frame = {20, 21, 22}, 2
assert(draw() and builds == 1 and reads == 2, "unchanged manifest repainted")
widget:SelectionChanged({11})
assert(not draw() and reads == 3 and live == 0, "previous cargo persisted on another transport")
cargo[11], frame = {22}, 3
assert(draw() and table.concat(portraits) == "#3" and not label)
cargo[11], frame = {20}, 4
assert(draw() and table.concat(portraits) == "#2", "same-size cargo swap missed")
cargo[11], frame = nil, 5
assert(not draw() and live == 0, "lost transport still has cargo")
hidden = true
widget:SelectionChanged({10})
assert(not draw() and reads == 6)
hidden = false
assert(draw() and reads == 7)
widget:ViewResize(1280, 720)
assert(draw() and reads == 7 and builds == 5)
widget:SelectionChanged({20})
assert(not draw() and live == 0)
selected = {}
for i = 1, 1500 do selected[i] = i end
widget:SelectionChanged(selected)
for i = 1, 60 do
    frame = frame + 1
    assert(not draw())
end
assert(selections == 1 and reads == 7, "scanned a non-transport selection")
widget:Shutdown()
assert(live == 0)
print("Transport selection and cargo refresh passed")
