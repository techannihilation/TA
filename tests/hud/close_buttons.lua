-- Run with lua5.1 tests/hud/close_buttons.lua from the game root.
local mx, my, scale, now, highlighted, lists = 0, 0, 1, 1, false, 0
local function noop() end
local function screen() return 1920, 1080 end
local function stub(t) return setmetatable(t, {__index = function() return noop end}) end
local red
local gl = stub({
    LoadFont = function() return stub({}) end,
    CreateList = function() lists = lists + 1 return lists end,
    Color = function(r,g,b,a) red = r == 1 and g == 0.36 and b == 0.26 and a == 0.24 end,
    Rect = function(l,b,r,t)
        if red then
            assert(mx >= l and mx <= r and my >= b and my <= t, "highlight missed the cursor")
            highlighted = true
        end
    end,
})
local spring = stub({
    GetViewGeometry = screen, GetGameFrame = function() return 30 end,
    GetMouseState = function() return mx, my end,
    GetGameSpeed = function() return 1,1,true end,
    GetTimer = function() return now end,
    DiffTimers = function(a,b) return a-b end,
    GetConfigFloat = function() return scale end,
    GetModOptions = function() return {} end,
})
local function loadWidget(name)
    local env = setmetatable({
        widget = {}, Spring = spring, WG = {}, gl = gl, GL = {}, include = noop,
        LUAUI_DIRNAME = "LuaUI/", Engine = {version = "test"},
        Game = setmetatable({}, {__index = function() return 1 end}),
        os = {clock = function() return now end},
        widgetHandler = stub({GetViewSizes = screen}),
        VFS = {FileExists = function() return true end, LoadFile = noop},
    }, {__index = _G})
    function env.VFS.Include(path)
        if path == "modoptions.lua" then return {} end
        local file = assert(path:match("^LuaUI/Widgets/(.*)"))
        return setfenv(assert(loadfile("luaui/widgets/" .. file)), env)()
    end
    setfenv(assert(loadfile("luaui/widgets/gui_" .. name .. ".lua")), env)()
    env.widget:Initialize()
    return env.widget, env.WG
end

local function check(w, x, y)
    mx, my, highlighted = x, y, false
    w:DrawScreen()
    assert(highlighted, "missing close highlight in " .. w:GetInfo().name)
    local cached = lists
    mx, highlighted = x-60, false
    w:DrawScreen()
    assert(not highlighted and lists == cached, "hover lingered or rebuilt the window")
end

for name, key in pairs({keybind_info="keybinds", changelog_info="changelog", commands_info="commands", gameinfo="gameinfo"}) do
    local w, wg = loadWidget(name)
    for _, factor in ipairs({0.5, 1.1}) do
        scale = factor
        w:ViewResize()
        wg[key].toggle(true)
        local s = 1.875 * 0.70 * 0.75 * scale
        if key == "keybinds" then s = s * 1.177 end
        if key == "commands" then s = math.min(0.9*1.875*scale, 1920/1100, 1080/600) end
        if key == "gameinfo" then s = 0.75 + 1920*1080/7500000 end
        local x, y = 960 + ((key == "gameinfo" and 200 or 525)-21)*s, 540 + 239*s
        check(w, x, y)
        if key ~= "gameinfo" then
            local before = lists
            assert(w:MousePress(x, y, 2))
            w:MouseMove(x-32, y-44)
            w:MouseRelease(x-32, y-44, 2)
            assert(not w:IsAbove(x, y), "original close button still active")
            check(w, x-32, y-44)
            assert(lists == before, "drag rebuilt a cached window")
            assert(w:MousePress(960, 540, 2))
            w:MouseMove(992, 584)
            w:MouseRelease(992, 584, 2)
            check(w, x, y)
        end
        w:MouseRelease(x, y, 1)
        assert(not w:IsAbove(x, y), "highlight and click target disagree")
    end
end
local pause = loadWidget("pausescreen")
pause:DrawScreen()
now = now + 1
for _, factor in ipairs({0.5, 1.1}) do
    scale = factor
    pause:ViewResize()
    local s = 1.875 * scale
    check(pause, 960 + (152-10)*s, 540 + (39-10)*s)
end
print("Close button hover checks passed")
