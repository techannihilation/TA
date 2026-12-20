-- Run with lua5.1 tests/hud/initial_queue.lua from the game root.
local widget, WG, defs = {}, {}, {}
local names = setmetatable({}, {__index = function(t, name)
    local def = {name=name, id=#defs+1, xsize=2, zsize=2, extractsMetal=0, maxWeaponRange=0,
        buildSpeed=100, buildTime=200, metalCost=50, energyCost=80,
        humanName=name, tooltip="Produces Energy"}
    defs[def.id], t[name] = def, def
    return def
end})
names.armcom.buildOptions = {names.armwin.id, names.armsolar.id}
names.corcom.buildOptions = {names.corwin.id, names.corsolar.id}
names.corwin.metalCost = 60
local mx, my, scale, shift = 0, 0, 1, false
local gl = setmetatable({}, {__index = function() return function() end end})
local labels, portraits, orders = {}, {}, {}
local builds, deleted, removed = 0, 0, false
function gl.GetViewSizes() return 1024, 576 end
function gl.GetTextWidth(s) return #s*0.52 end
function gl.Text(s) labels[s] = true end
function gl.Texture(path) if path then portraits[path] = true end return true end
function gl.CreateList(fn)
    builds, labels, portraits = builds+1, {}, {}
    fn()
    return builds
end
function gl.DeleteList() deleted = deleted+1 end
local env = setmetatable({
    widget = widget, WG = WG, GL = {}, gl = gl, VFS = {}, UnitDefs = defs, UnitDefNames = names,
    Game = {startPosType=3, mapSizeX=1000, mapSizeZ=1000, gameID="test"},
    widgetHandler = {
        knownWidgets = {},
        RemoveWidget = function() removed = true end,
    },
    Spring = {
        GetMyTeamID = function() return 1 end,
        GetTeamRulesParam = function() end,
        GetModOptions = function() return {} end,
        GetTeamInfo = function() return 0,0,false,false,"arm" end,
        GetSideData = function() return "armcom" end,
        GetGameSeconds = function() return 0 end,
        GetGameFrame = function() return 0 end,
        GetSpectatingState = function() return false end,
        GetMiniMapGeometry = function() return 0,460,116,116,false,false end,
        GetConfigFloat = function(k, d) return k == "TechaHUDScale" and scale or d end,
        IsGUIHidden = function() return false end,
        GetScreenGeometry = gl.GetViewSizes,
        GetMouseState = function() return mx,my end,
        GetMapDrawMode = function() return "normal" end,
        GetModKeyState = function() return false,false,false,shift end,
        GetBuildFacing = function() return 0 end,
        SetBuildFacing = function() end,
        TraceScreenRay = function(x,y) return "ground",{x,0,y} end,
        TestBuildOrder = function() return 1 end,
        Pos2BuildPos = function(id,x,y,z) return x,y,z end,
        GetTeamUnits = function() return {40} end,
        GetUnitDefID = function() return names.corcom.id end,
        GetUnitRulesParam = function() return 1 end,
        GetMyPlayerID = function() return 1 end,
        SendCommands = function() end,
        GiveOrderToUnit = function(id, cmd, pos, opts)
            assert(id == 40 and opts[1] == "shift")
            orders[#orders+1] = {cmd,pos[1]}
        end,
    },
}, {__index=_G})
function env.VFS.Include() return setfenv(assert(loadfile("luaui/widgets/Include/Classic.lua")), env)() end
function env.VFS.FileExists(path) return path == "LuaUI/Images/oldunitpics/armwin.png" end
setfenv(assert(loadfile("luaui/widgets/unit_initial_queue.lua")), env)()
widget:Initialize()
widget:DrawScreen()
assert(labels["INITIAL QUEUE"] and labels["0"] and portraits["#"..names.armwin.id])
mx,my = 20,288
assert(widget:GetTooltip(mx,my):find("Build armwin"))
assert(widget:MousePress(mx,my,1) and WG.PreGameCommand.cmdID == -names.armwin.id)
for _ = 1, 25 do widget:DrawScreen() end
assert(builds == 1, "hover or selection repainted portraits")
assert(widget:MousePress(300,300,1))
widget:DrawScreen()
assert(labels["1"] and labels["50"] and labels["80"] and labels["2.0 s"])
assert(widget:TextCommand("buildunit_armsolar"))
shift = true
assert(widget:MousePress(500,300,1))
widget:DrawScreen()
assert(labels["2"] and labels["100"] and labels["160"] and labels["4.0 s"])
assert(widget:MousePress(500,300,1))
widget:DrawScreen()
assert(labels["1"], "shift-click did not remove the clashing order")
WG.OtaIcons = true
widget:DrawScreen()
assert(portraits["LuaUI/Images/oldunitpics/armwin.png"])
scale = 0.5
widget:ViewResize()
widget:DrawScreen()
assert(widget:IsAbove(12,288) and not widget:IsAbove(120,288))
assert(widget:MousePress(12,288,2))
widget:MouseMove(112,288,100,0,2)
widget:MouseRelease(112,288,2)
assert(not widget:IsAbove(12,288) and widget:GetTooltip(112,288):find("armwin"))
assert(widget:GetConfigData().buildQueue[1][1] == names.armwin.id)
WG.faction_change(names.corcom.id)
widget:DrawScreen()
assert(labels["60"] and portraits["#"..names.corwin.id], "faction change did not update costs and portraits")
widget:GameFrame(2)
assert(removed and #orders == 1 and orders[1][1] == -names.corwin.id and orders[1][2] == 300)
widget:Shutdown()
assert(deleted == builds and not WG.faction_change and not WG.PreGameCommand)
print("Classic pregame queue, costs, input, and dispatch passed")
