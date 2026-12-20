-- Run with lua5.1 tests/hud/deck.lua from the game root.
local function noop() end
local mx, my, scale = 30, 430, 1
local selected, optionsOpen = 1, false
local commands, defs, clicks = {}, {}, {}
local layout, recording, texture, firstTop
local warmed, drawn, labels = {}, {}, {}
local created, deleted = 0, 0
local widget, WG = {}, {options = {isvisible = function() return optionsOpen end}}

-- A first-use picture upload inside a GL list produces white factory tiles.
local gl = setmetatable({
    GetTextWidth = function(s) return #s * 0.57 end,
    Text = function(text) labels[text] = true end,
    Texture = function(path)
        texture = path
        if not path then return true end
        if recording then
            assert(warmed[path], "uninitialized texture " .. path)
            drawn[path] = true
        else
            warmed[path] = true
        end
        return true
    end,
    TexRect = function(x, y, right, top)
        if texture == "#1" then firstTop = top end
    end,
    CreateList = function(fn)
        recording, drawn, labels = true, {}, {}
        fn()
        recording = false
        created = created + 1
        return created
    end,
    DeleteList = function() deleted = deleted + 1 end,
}, {__index = function() return noop end})

local env = setmetatable({
    widget = widget, WG = WG, gl = gl, GL = {}, UnitDefs = defs,
    VFS = {FileExists = function(path)
        return path == "LuaUI/Images/oldunitpics/unit1.png"
    end},
    CMD = {ATTACK = 20, STOP = 0, STOCKPILE = 100, CLOAK = 95},
    widgetHandler = {
        GetViewSizes = function() return 1024, 576 end,
        ConfigLayoutHandler = function(_, callback) layout = callback end,
        CommandsChanged = function() widget:CommandsChanged() end,
    },
    Spring = {
        GetConfigFloat = function(key, default) return key == "TechaHUDScale" and scale or default end,
        GetMouseState = function() return mx, my end,
        GetModKeyState = function() return true, true, false, true end,
        IsGUIHidden = function() return false end,
        GetActiveCommand = noop,
        GetActiveCmdDescs = function() return commands end,
        GetSelectedUnitsCount = function() return selected end,
        GetCmdDescIndex = function(id) return 2000 + id end,
        SetActiveCommand = function(...) clicks[#clicks+1] = {...} end,
        ForceLayoutUpdate = noop,
    },
}, {__index = _G})
env.VFS.Include = function()
    return setfenv(assert(loadfile("luaui/widgets/Include/Classic.lua")), env)()
end
setfenv(assert(loadfile("luaui/widgets/gui_red_buildordermenu.lua")), env)()

-- Enough buttons to exercise independent order and construction pages.
for i = 1, 36 do
    defs[i] = {name = "unit" .. i, metalCost = i * 75}
    commands[i] = {id = -i, action = "buildunit_unit" .. i, type = 20, tooltip = "Build " .. i}
end
commands[1].params = {"@@3"}
for i = 1, 20 do
    commands[#commands+1] = {id = 100+i, type = 1, name = "Order " .. i, action = "action"}
end
commands[#commands+1] = {
    id = 77, type = 5, name = "Repeat", action = "repeat",
    params = {"@@0", "@@Repeat off", "@@Repeat on"},
}

local function refresh()
    layout(2, 8, #commands, commands)
    widget:Update(0.1)
    widget:DrawScreen()
end

widget:SetConfigData({Config = {ordermenu = {px = 0, py = 167}}, oldUnitpics = true})
widget:Initialize()
assert(WG.OtaIcons, "saved legacy icon preference was lost")
assert(widget:TextCommand("otaicons") and not widget:GetConfigData().oldUnitpics)
refresh()
assert(WG.hoverID == 77 and labels.off, "state commands should come first")
assert(labels["x3"] and not labels["75"] and not labels["150"], "only queue counts belong on build portraits")
assert(drawn["#1"] and drawn["#30"] and not warmed["#31"], "load only visible Techa portraits")
assert(widget:MousePress(mx, my, 1))
assert(clicks[1][1] == 2077 and clicks[1][3] and not clicks[1][4], "left click")
mx, my = 15, 270
refresh()
assert(WG.hoverID == -1 and widget:GetTooltip(mx, my) == "Build 1")
assert(widget:GetTooltip(mx, 280) == "Previous page")
for _, y in ipairs({292, 313}) do
    assert(widget:GetTooltip(17, y) == "Previous page" and widget:GetTooltip(177, y) == "Next page")
    assert(widget:GetTooltip(40, y) ~= "Previous page" and widget:GetTooltip(154, y) ~= "Next page",
        "arrow highlights must stop before the divider lines")
end
assert(firstTop and firstTop + 448 <= 280 and firstTop + 448 > 279,
    "first portrait must stop at the construction pager")
assert(widget:MousePress(mx, my, 3))
assert(clicks[2][1] == 1999 and not clicks[2][3] and clicks[2][4] and clicks[2][8], "shift-right click")
for i = 1, 100 do refresh() end
assert(created == 1, "unchanged menu or hover rebuilt the list")
commands[1] = {id = -1, action = "buildunit_unit1", type = 20, params = {4}}
refresh()
assert(created == 2 and labels["x4"], "queue update was lost")

assert(widget:MouseWheel(false))
refresh()
assert(WG.hoverID == -1, "wheel changed the construction page")
for _, button in ipairs({2, 3, 4, 5}) do
    assert(widget:MousePress(171, 292, button))
    widget:MouseRelease(171, 292, button)
    refresh()
    assert(WG.hoverID == -1, "only left clicks on arrows should switch pages")
end
assert(widget:MousePress(171, 292, 1))
refresh()
assert(WG.hoverID == -31 and drawn["#31"], "next construction page")
local twoPages = created
assert(widget:MousePress(15, 292, 1))
refresh()
assert(WG.hoverID == -1, "previous construction page")
assert(created == twoPages, "switching back to the last page must reuse the panel")
widget:FontsChanged()
refresh()
assert(created == twoPages+1, "old text must be invalidated")
assert(widget:MousePress(171, 313, 1))
refresh()
assert(widget:GetTooltip(25, 430) == "Order 20" and WG.hoverID == -1, "order page moved the palette")
assert(widget:MousePress(15, 313, 1))
refresh()
assert(widget:GetTooltip(25, 430) == "Repeat")

assert(widget:TextCommand("otaicons"))
refresh()
assert(drawn["LuaUI/Images/oldunitpics/unit1.png"], "old portrait was not drawn")
assert(drawn["#2"] and not drawn["#1"], "a missing old portrait should use the current art")
assert(labels["x4"] and not labels["75"] and widget:GetConfigData().oldUnitpics)
scale = 0.50
mx, my = 10, 421
widget:ViewResize()
refresh()
assert(not widget:IsAbove(98, my), "the previous deck still captures clicks")
assert(WG.hoverID == -1 and widget:MousePress(mx, my, 1) and clicks[#clicks][1] == 1999,
    "scaled deck did not target the first construction icon")
local shrunk = created
for i = 1, 100 do refresh() end
assert(created == shrunk, "scaled deck was rebuilt without changes")
scale = 1.05
widget:ViewResize()
refresh()
assert(not widget:IsAbove(15, 78), "expanded menu overlaps the unit readout")
optionsOpen = true
refresh()
assert(not WG.hoverID and not widget:MousePress(20, 430, 1), "click leaked through options")
optionsOpen = false
local function cloak(state)
    return {id=37382, type=5, action="wantcloak", name="Cloak State",
            params={state, "Decloaked", "Cloaked"}}
end
commands = {cloak(0)}
refresh()
assert(labels.Cloak and labels.Off and not labels.Visible, "cloak name must remain visible when off")
commands = {cloak(1)}
refresh()
assert(labels.Cloak and labels.On and not labels.Cloaked, "cloak name must remain visible when on")
commands = {
    {id=95, action="cloak", type=5, params={"@@0", "UnCloaked", "Cloaked"}},
    {id=45, action="firestate", type=5, params={2, "Hold fire", "Return fire", "Fire at will"}},
    {id=50, action="movestate", type=5, params={0, "Hold pos", "Maneuver", "Roam"}},
    {id=75, action="loadunits", type=1, name="Load units"},
    {id=80, action="manualfire", type=1, name="ManualFire", tooltip="ManualFire: test"},
}
refresh()
assert(labels.Cloak and labels.Off and labels.Fire and labels["at Will"] and labels.Position)
assert(labels.Load and labels["D-Gun"] and widget:GetTooltip(172, 420) == "D-Gun: test")
commands = {{id=31411, type=0, action="morph", texture="#1", disabled=true}}
refresh()
assert(drawn["LuaUI/Images/oldunitpics/unit1.png"] and not labels.Morph,
    "a single disabled morph should still show the target portrait")
assert(widget:TextCommand("otaicons"))
refresh()
assert(drawn["#1"], "morph ignored the portrait setting")
commands[2] = {id=31412, type=0, action="morph", texture="#2"}
refresh()
assert(drawn["#1"] and drawn["#2"], "each morph needs its own portrait")
commands = {{id=32411, type=0, action="stopmorph", texture="#1"}}
refresh()
assert(labels.Stop and labels.morph and not drawn["#1"], "keep Stop morph distinct")
selected = 0
refresh()
assert(not widget:IsAbove(20, 417), "menu still visible after deselection")
widget:Shutdown()
assert(created == deleted, "display list leak")
print("Classic command and build menu checks passed")
