-- Run with lua5.1 tests/hud/console.lua from the game root.
local function noop() end
local widget, objects, painted = {}, {}, {}
local builds, blits, deleted, widths = 0, 0, 0, 0
local ctrl = false
local env = setmetatable({
    widget = widget, Platform = {isHeadless = false}, GL = {},
    WG = {Red = {
        Version = 8, Screen = {},
        New = function() return function(o) objects[#objects + 1] = o return o end end,
        GetWidgetObjects = function() return objects end,
    }},
    gl = {
        GetViewSizes = function() return 1024, 576 end,
        GetTextWidth = function(s) widths = widths + 1 return #s * 0.5 end,
        Text = function(s) painted[#painted + 1] = s end,
        Color = noop, Rect = noop,
        CreateList = function(fn) builds = builds + 1 fn() return builds end,
        CallList = function(id) assert(id == builds) blits = blits + 1 end,
        DeleteList = function() deleted = deleted + 1 end,
    },
    Spring = {
        GetConfigFloat = function(_, default) return default end,
        GetPlayerRoster = function() return {} end,
        GetMyAllyTeamID = function() return 0 end,
        GetModKeyState = function() return false, ctrl, false, false end,
        SendCommands = noop, IsGUIHidden = function() return false end,
    },
    VFS = {}, include = function() return dofile("luaui/configs/ui_config.lua") end,
}, {__index = _G})
env.VFS.Include = function()
    return setfenv(assert(loadfile('luaui/widgets/Include/Classic.lua')), env)()
end
setfenv(assert(loadfile('luaui/widgets/gui_red_console.lua')), env)()
widget:Initialize()
local area, background = objects[1], objects[2]
local function frame(dt)
    widget:Update(dt)
    widget:DrawScreen()
end
frame(0.1)
assert(builds == 0)
widget:AddConsoleLine("Ready")
widget:AddConsoleLine("Ready")
assert(widths == 2, "short messages should only need one width measurement")
for i = 1, 100 do frame(0.01) end
assert(builds == 1 and blits == 100)
assert(painted[1]:find("Ready") and painted[2] == "2x", "duplicate line count lost")
widget:ViewResize(1280, 720)
frame(0.1)
assert(builds == 2)
frame(16)
assert(blits == 101 and background.active == false, "expired lines remained visible")
ctrl = true
area:onupdate()
area.mousewheel(true, 0, 0, area)
frame(0.1)
assert(builds == 3 and painted[#painted]:find("Ready"), "short history could not be recalled")
widget:Shutdown()
assert(deleted == builds)
print("Console cache, expiration and history passed")
