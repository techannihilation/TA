-- Run with lua5.1 tests/hud/minimap.lua from the game root.
local x, y, down, camera, scale = 640, 350, false, "spring", 1
local relativeLayouts = 0
local frames, layouts, builds, handles = 0, 0, 0, 0
local function noop() end
local WG = {Red_Drawing = {
    version = 8, Rect = noop, Border = noop,
    TexRect = function() handles = handles + 1 end,
}}
local handler = {orderList = {}, GetViewSizes = function() return 1280, 720 end}
local Spring = {
    GetMouseState = function() return x, 720 - y, down, false, false end,
    GetConfigString = function(_, default) return default end,
    GetConfigFloat = function(_, default) return scale or default end,
    GetMiniMapGeometry = function() return 0,0,0,0,false,false end,
    GetCameraState = function(asTable) assert(asTable == false) return camera end,
    SendCommands = function(cmd)
        assert(cmd:find("^minimap geometry "))
        layouts = layouts + 1
    end,
}
local gl = {
    ConfigMiniMap = function() relativeLayouts = relativeLayouts + 1 end,
    SlaveMiniMap = noop, ResetState = noop, ResetMatrices = noop,
    Color = noop, Rect = noop, CallList = noop, DeleteList = noop,
    DrawMiniMap = function() frames = frames + 1 end,
    CreateList = function(fn, ...) builds = builds + 1 fn(...) return builds end,
}
local function loadWidget(name)
    local env = setmetatable({
        WG = WG, widget = {}, widgetHandler = handler,
        Spring = Spring, gl = gl, VFS = {}, Game = {mapX = 1, mapY = 2, mapSizeX = 4096, mapSizeZ = 8192},
    }, {__index = _G})
    env.VFS.Include = function()
        return setfenv(assert(loadfile('luaui/widgets/Include/Classic.lua')), env)()
    end
    setfenv(assert(loadfile("luaui/widgets/" .. name .. ".lua")), env)()
    local w = env.widget
    w.whInfo = w:GetInfo()
    handler.orderList[w.whInfo.name] = 1
    w:Initialize()
    return w
end
local red = loadWidget("red_ui_framework")
local map = loadWidget("gui_red_minimap")
local move, resize, panel = unpack(WG.Red.GetWidgetObjects(map))
local function step(n)
    for i = 1, n do
        red:Update(0.02)
        map:Update()
        map:DrawScreen()
    end
end
step(30)
local idle, sentBefore, builtBefore = handles, layouts, builds
local update, updates = panel.onupdate, 0
panel.onupdate = function(self)
    updates = updates + 1
    update(self)
end
step(90)
assert(updates == 0, "settled minimap still processing distant pointer events")
assert(frames == 120 and layouts == sentBefore and builds == builtBefore, "idle geometry or frame rebuilt")
assert(idle == handles, "hidden handles still being drawn")
x, y = 16, 16
step(20)
assert(updates > 0 and handles > idle and move.active ~= false and not move.alphamult)
local function drag(button, dx, dy)
    x, y = button.px + 2, button.py + 3
    step(1)
    assert(red:IsAbove(x, y) and red:MousePress(x, y, 1))
    down = true
    step(1)
    assert(button.wasclicked)
    x, y = x + dx, y + dy
    step(1)
    down = false
    step(2)
    assert(not button.wasclicked)
end
drag(move, 160, 80)
assert(math.abs(panel.px - 160) < 0.001 and math.abs(panel.py - 80) < 0.001, "lost drag outside original bounds")
local width = panel.sx
drag(resize, 90, 40)
assert(math.abs(panel.sx - width - 90) < 0.001)
x, y = 950, 500
step(5)
assert(move.alphamult and move.alphamult < 1 and move.alphamult > 0)
step(20)
assert(not move.alphamult and not red:IsAbove(x, y))
-- Enter the handle from outside the minimap after both controls have faded.
local relative = loadWidget("minimap_relative")
relative:ViewResize(1280, 720)
assert(relativeLayouts == 0, "relative minimap overwrote the draggable map")
drag(resize, -50, -30)
assert(math.abs(panel.sx - width - 40) < 0.001, "could not shrink after leaving map")
drag(resize, -500, -500)
assert(math.abs(panel.sx - 2*resize.sx) < 0.001 and panel.sy >= resize.sy)
drag(move, -50, -20)
assert(math.abs(panel.px - 110) < 0.001, "minimum size blocked movement")
drag(resize, 100, 100)
assert(panel.sx > 100 and panel.sy > 100, "resize stuck after reaching minimum")
camera = "ov"
step(5)
local hidden, sent = frames, layouts
step(25)
assert(frames == hidden and layouts == sent, "overview still drawing or updating geometry")
scale, camera = 0.5, "spring"
map:ViewResize(1280,720)
step(12)
assert(frames > hidden and layouts > sent)
x, y = 950, 500
local wheel, releases = 0, 0
WG.Red.New({GetInfo = function() return {name = "history"} end,
    whInfo = {name = "history"}})({"area", px=900, py=450, sx=100, sy=100,
    overridewheel=true, mousewheel=function(up) assert(not up) wheel=wheel+1 end,
    mouserelease={{1, function() releases = releases + 1 end}},
})
step(1)
assert(red:MouseWheel(false, -1))
down = true
step(2)
down = false
step(4)
assert(wheel == 1 and releases == 1, "repeated or dropped mouse event")
map:Shutdown()
relative:ViewResize(1280, 720)
assert(relativeLayouts == 1, "relative minimap did not resume")
print("Minimap geometry, fades, dragging and wheel handling passed")
