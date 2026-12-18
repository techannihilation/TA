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
env.VFS.Include = function()
    return setfenv(assert(loadfile('luaui/widgets/Include/Classic.lua')), env)()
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
spring.GetPlayerInfo, spring.GetSpectatingState, spring.IsReplay = noop, noop, noop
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
allies:Shutdown()
assert(lists == deleted)
print("Live factory, selection and ally resource scaling and display list reuse passed")
