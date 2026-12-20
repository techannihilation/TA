-- Run with lua5.1 tests/hud/pause.lua from the game root.
local now, draws, textures, active, key = 0, 0, 0, false, "Any+pause"
local widget, labels = {}, {}
local alpha, blits
local function noop() end
local function stub(t) return setmetatable(t, {__index = function() return noop end}) end
local env = setmetatable({
    widget = widget, GL = {}, VFS = {},
    widgetHandler = {
        GetViewSizes = function() return 1920, 1080 end,
        UpdateCallIn = function(_, name) if name == "DrawScreen" then active = true end end,
        RemoveCallIn = function(_, name) if name == "DrawScreen" then active = false end end,
    },
    Spring = {
        GetTimer = function() return now end,
        DiffTimers = function(a,b) return a-b end,
        GetGameSpeed = function() return 1,1,false end,
        GetActionHotKeys = function() return {key} end,
        GetConfigFloat = function(_, default) return default end,
        GetMouseState = function() return 0,0 end,
        IsGUIHidden = function() return false end,
    },
    gl = stub({
        LoadFont = function() return stub({}) end,
        GetTextWidth = function(s) return #s * 0.55 end,
        Text = function(s) labels[s] = true end,
        CreateTexture = function() textures = textures+1 return textures end,
        DeleteTexture = function() textures = textures-1 end,
        RenderToTexture = function(_, fn, ...) draws = draws+1 fn(...) end,
        CreateList = function() return 1 end,
        CallList = function() blits[#blits+1] = 1 end,
        Color = function(r,g,b,a) alpha = {r,g,b,a} end,
        TexRect = function()
            assert(alpha[1] == alpha[4] and alpha[2] == alpha[4] and alpha[3] == alpha[4],
                "cached textures must fade in premultiplied color")
            blits[#blits+1] = alpha[4]
        end,
    }),
}, {__index = _G})
function env.VFS.Include(path)
    return setfenv(assert(loadfile("luaui/widgets/" .. path:match("Widgets/(.*)"))), env)()
end
setfenv(assert(loadfile("luaui/widgets/gui_pausescreen.lua")), env)()
local function frame(dt)
    assert(active)
    now, blits = now+dt, {}
    widget:DrawScreen()
    assert(blits[1] == blits[2], "dial and panel opacity must match")
    return blits[1]
end
widget:Initialize()
assert(not active and not widget:IsAbove(960, 540) and textures == 0)
widget:GamePaused(1, true)
local first = frame(0.1)
assert(first > 0 and first < 1 and labels.PAUSE)
widget:GamePaused(1, false)
assert(not widget:IsAbove(960, 540) and frame(0.02) < first)
widget:GamePaused(1, true)
assert(frame(0.4) == 1 and widget:IsAbove(960, 540))
assert(not widget:MousePress(0, 0, 1))
for _, button in ipairs({1, 3}) do
    assert(widget:MousePress(960, 540, button))
    assert(not widget:IsAbove(960, 540) and not widget:MousePress(960, 540, 1))
    assert(frame(0.3) == 0.2 and draws == 2, "dimming must reuse both textures")
    widget:GamePaused(1, false)
    assert(not frame(0.3) and not active)
    widget:GamePaused(1, true)
    assert(frame(0.4) == (button == 1 and 1 or 0.2))
end
assert(draws == 2)
widget:GamePaused(1, false)
frame(1)
key = "p"
widget:GamePaused(1, true)
assert(frame(1) == 0.2 and labels.P and draws == 3)
widget:Shutdown()
assert(textures == 0)
print("Classic pause transitions, dimming and cache passed")
