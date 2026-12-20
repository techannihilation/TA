-- Run with lua5.1 tests/hud/volume.lua from the game root.
local widget, active, label = {}, false, nil
local now, volume, sounds = 0, 80, 0
local function noop() end
local env = setmetatable({
    widget = widget, GL = {}, VFS = {}, LUAUI_DIRNAME = "LuaUI/",
    gl = setmetatable({
        GetViewSizes = function() return 1920, 1080 end,
        Text = function(text) if text ~= "Volume" then label = text end end,
    }, {__index = function() return noop end}),
    widgetHandler = {
        RemoveCallIn = function(_, name) assert(name == "DrawScreen") active = false end,
        UpdateCallIn = function(_, name) assert(name == "DrawScreen" and not active) active = true end,
    },
    Spring = {
        GetKeyCode = function(key) return key end,
        GetConfigFloat = function(_, default) return default end,
        GetConfigInt = function() return volume end,
        SetConfigInt = function(key, value) assert(key == "snd_volmaster") volume = value end,
        PlaySoundFile = function() sounds = sounds + 1 end,
        GetTimer = function() return now end,
        DiffTimers = function(a,b) return a-b end,
    },
}, {__index = _G})
env.VFS.Include = function()
    return setfenv(assert(loadfile("luaui/widgets/Include/Classic.lua")), env)()
end
setfenv(assert(loadfile("luaui/widgets/snd_volume_osd.lua")), env)()
widget:Initialize()
assert(not active and not widget:KeyPress("numpad+", {alt=true}))
assert(not widget:KeyPress("=", {}) and not widget:KeyPress("-", {shift=true}))
assert(widget:KeyPress("=", {shift=true}) and active and volume == 82)
widget:DrawScreen()
assert(label == "82%")
now = 2
assert(widget:KeyPress("numpad-", {}, true) and volume == 80 and sounds == 1)
now = 4
widget:DrawScreen()
assert(active and label == "80%", "repeat should extend the timeout")
now = 5
widget:DrawScreen()
assert(not active, "the hidden indicator should stop drawing")
volume = 1
assert(widget:KeyPress("-", {}) and active and volume == 0)
widget:DrawScreen()
assert(label == "0%")
volume = 99
assert(widget:KeyPress("+", {}) and volume == 100)
volume = 140
assert(widget:KeyPress("numpad-", {}) and volume == 138)
print("Classic volume shortcuts and indicator timeout passed")
