-- Run with lua5.1 tests/hud/scale.lua from the game root.
local scale, x, y = 1, 0, 0
local reads, lists, deleted, calls = 0, 0, 0, 0
local order, producing, progress
local function noop() end
local function screen() return 1920, 1080 end
local function team() return 0 end
local env = setmetatable({
    WG = {}, GL = {}, VFS = {}, Game = {mapX = 1, mapY = 1},
    UnitDefs = {
        {isFactory = true, buildOptions = {2, 3}, name = "lab"},
        {name = "bot1"}, {name = "bot2"},
    },
    widgetHandler = {GetViewSizes = screen},
    gl = setmetatable({
        Texture = function() return true end,
        GetTextWidth = function(s) return #s * 0.6 end,
        CreateList = function(fn, ...)
            fn(...)
            lists = lists + 1
            return lists
        end,
        CallList = function(id) assert(id) calls = calls + 1 end,
        DeleteList = function(id) assert(id) deleted = deleted + 1 end,
    }, {__index = function() return noop end}),
    Spring = {
        GetTimer = noop, GetGameFrame = team, GetMyTeamID = team, IsGUIHidden = noop,
        GetMouseState = function() return x, y end,
        GetModKeyState = noop, PlaySoundFile = noop, GetFullBuildQueue = noop,
        GetConfigFloat = function(key, default) return key == "TechaHUDScale" and scale or default end,
        GetTeamUnits = function() return {11,12,13} end,
        GetUnitDefID = function(id) return id == 99 and 2 or 1 end,
        GetUnitIsBuilding = function(id) if id == 11 then return producing end end,
        GetUnitHealth = function(id) return nil, nil, nil, nil, id == 99 and progress or 1 end,
        GetUnitStates = function() return {} end,
        GiveOrderToUnit = function(id, cmd) order = {id, cmd} end,
        GetSelectedUnitsCount = function() return 1001 end,
        GetSelectedUnitsCounts = function()
            reads = reads + 1
            return {[2] = 1000, [3] = 1}, 2
        end,
    },
}, {__index = _G})
env.VFS.Include = function(path)
    local file = assert(path:match("^LuaUI/Widgets/(.*)"))
    return setfenv(assert(loadfile("luaui/widgets/" .. file)), env)()
end
local function loadWidget(name)
    env.widget = {}
    setfenv(assert(loadfile("luaui/widgets/" .. name .. ".lua")), env)()
    env.widget:Initialize()
    return env.widget
end

local factory = loadWidget("gui_buildbar")
local function frame(dt)
    factory:Update(dt or 0.01)
    factory:DrawScreen()
end
frame()
assert(lists == 3 and calls == 3 and factory:IsAbove(1860,700))
scale = 0.50
factory:ViewResize(screen())
frame()
assert(lists == 6 and not factory:IsAbove(1860,700), "stale factory bounds after resizing")
x, y = 1910, 610
assert(factory:IsAbove(x,y), "small factory did not receive mouse events")
frame()
local afterHover = lists
for i = 1, 120 do frame() end
assert(lists == afterHover, "unchanged hovered factories rebuilt display lists")
x = 1845
assert(factory:IsAbove(x,y) and factory:MousePress(x,y,1))
factory:MouseRelease(x,y,1)
assert(order[1] == 11 and order[2] == -3, "scaled build option targeted the wrong factory or unit")
frame()
local idle = lists
producing, progress = 99, 0.25
frame(0.6)
assert(lists == idle+1, "production should only update the affected factory")
progress = 0.6
frame(0.6)
assert(lists == idle+2)
x, y = 1910, 545
assert(factory:IsAbove(x,y), "last factory should remain reachable")
factory:UnitDestroyed(11,1,0)
frame()
x = 1845
assert(factory:IsAbove(x,y) and factory:MousePress(x,y,1))
factory:MouseRelease(x,y,1)
assert(order[1] == 13, "removing an earlier row invalidated an open menu")
assert(lists - deleted == 2, "stale display list after factory destruction")
factory:Shutdown()
assert(lists == deleted)

scale = 1
local selection = loadWidget("gui_selected_units_buttons")
selection:Update(0.1)
selection:DrawScreen()
local firstGrid = lists
for i = 1, 120 do selection:DrawScreen() end
assert(lists == firstGrid, "idle selection was repainted")
assert(selection:IsAbove(900, 20))
scale = 0.50
selection:ViewResize(screen())
assert(not selection:IsAbove(900,20) and selection:IsAbove(945,10))
selection:DrawScreen()
assert(reads == 1 and lists == firstGrid + 1, "resizing should reuse counts and redraw once")
selection:SelectionChanged()
selection:Update(0.1)
selection:DrawScreen()
assert(reads == 2 and lists == firstGrid + 1, "identical counts repainted the grid")
selection:Shutdown()
assert(lists == deleted)
-- Legacy ally bars are one pixel tall at the lower end of the slider.
local transfers = {}
local spring = env.Spring
env.gl.GetViewSizes = function() return 1600, 900 end
spring.GetMyAllyTeamID = team
spring.GetTeamList = function() return {0, 1, 2} end
local stock = 10
spring.GetTeamResources = function() return stock, 100, 0, 5, 0, 0, 0, 0 end
spring.GetTeamColor = function() return 1, 1, 1 end
spring.GetPlayerList = function() return {} end
local spectating = false
spring.GetPlayerInfo, spring.IsReplay = noop, noop
spring.GetSpectatingState = function() return spectating end
spring.ShareResources = function(id, kind, amount)
    assert(amount > 0)
    transfers[kind] = id
end
scale = 1
local allies = loadWidget("gui_ally_res")
assert(allies:IsAbove(1410,800))
scale = 0.50
allies:ViewResize(1600,900)
local built = lists
stock = 10.1
allies:GameFrame(2)
allies:Update()
assert(lists == built, "subpixel stock changes invalidated resource bars")
stock = 25
allies:GameFrame(3)
allies:Update()
assert(lists == built + 1, "visible stock change must redraw resource bars")
assert(not allies:IsAbove(1410,800), "legacy panel retained its full-size input area")
assert(not allies:MousePress(1369,778,1), "left margin should not select a resource")
assert(allies:MousePress(1370,778,1))
allies:MouseMove(1380,771,10,-7,1)
allies:GameFrame(16)
allies:Update()
allies:MouseRelease(1380,771,1)
assert(transfers.energy == 2, "one-pixel energy bar could not be dragged to a second ally")
assert(allies:MousePress(1380,776,1))
allies:GameFrame(32)
allies:Update()
allies:MouseRelease(1380,776,1)
assert(transfers.metal == 1, "one-pixel metal bar did not send resources")
spectating = true
assert(not allies:MousePress(1380,776,1))
assert(allies:MousePress(1380,776,2))
local beforeDrag = lists
for i=1,10 do
    allies:MouseMove(1380-i*10,776-i*10,-10,-10,2)
    allies:DrawScreen()
end
assert(lists == beforeDrag, "dragging should reuse cached bars")
allies:MouseRelease(1280,676,2)
assert(allies:IsAbove(1280,676) and not allies:IsAbove(1380,776))
allies:ViewResize(1600,900)
spectating = false
assert(allies:MousePress(1280,676,1), "resource hit area did not move with bars")
allies:MouseRelease(1280,676,1)
allies:Shutdown()
assert(lists == deleted)
-- Stats should move both cached lists and keep sorting and close targets aligned.
scale = 1
env.gl.GetViewSizes = screen
env.widgetHandler.UpdateCallIn, env.widgetHandler.RemoveCallIn = noop, noop
spring.GetAllyTeamList = function() return {} end
local hoverRect
env.gl.Rect = function(...) hoverRect = {...} end
local stats = loadWidget("gui_teamstats")
env.WG.teamstats.toggle(true)
local startLists = lists
assert(stats:MousePress(960,540,2))
stats:MouseMove(1080,330)
stats:MouseRelease(1080,330,2)
assert(stats:IsAbove(1080,330) == "mainPanel" and not stats:IsAbove(960,540))
stats:DrawScreen()
assert(lists == startLists, "dragging should reuse both Stats lists")
stats:MousePress(5,5,1)
stats:MouseRelease(5,5,1)
stats:GameFrame(30)
assert(stats:IsAbove(1080,330) == "mainPanel", "Stats closed or moved after refresh")
stats:MousePress(650,330,1)
stats:MouseRelease(650,330,1)
assert(stats:GetConfigData().sortVar == "frame", "moved Stats header did not sort")
x, y = 1520, 360
assert(stats:IsAbove(x,y) == "close")
local cached = lists
hoverRect = nil
stats:DrawScreen()
assert(hoverRect and x-120 >= hoverRect[1] and x-120 <= hoverRect[3]
    and y+210 >= hoverRect[2] and y+210 <= hoverRect[4], "missing hover on moved Stats close button")
x, hoverRect = 1300, nil
stats:DrawScreen()
assert(not hoverRect and lists == cached, "Stats hover lingered or rebuilt the lists")
stats:MousePress(1520,360,1)
stats:MouseRelease(1520,360,1)
assert(not stats:IsAbove(1080,330))
stats:Shutdown()
assert(lists == deleted)
print("Live factory, selection, ally resources and Stats layout checks passed")
