-- Exercise the Classic roster with two allied teams, an enemy AI and a spectator.
local function noop() end
local function zero() return 0 end
local function teams(ally)
    if ally == 0 then return {0, 1} end
    if ally == 1 then return {2} end
    return {0, 1, 2, 3}
end
local function players(team)
    if not team or team == -1 then return {0, 3, 7} end
    return team == 0 and {0, 3} or {}
end
local spectating, country, localName = false, "??", "Player0"
local function player(id)
    if id ~= 0 and id ~= 3 and id ~= 7 then return end
    local name = id == 0 and localName or "Player" .. id
    return name, true, id == 7 or (id == 0 and spectating), 0, 0, 0, 0, country, 0, false, {}
end
local function team(id) return id, 0, false, id == 1 or id == 2, "arm", id >= 2 and 1 or 0 end
local factor, viewX, viewY, builds = 1, 1024, 576, 0
local received, threshold = 0, 1
local stock = {energy = 780, metal = 390}
local sent, messages, icons = {}, {}, {}
local mouseX, mouseY = 0, 0
local factions = {}
local texture, label
local labels = {}
local function iconRect(x, y)
    if texture and texture:find("advplayerslist/") then
        local name = texture:match("/(%w+)%.dds$")
        if name then
            icons[name] = icons[name] or {}
            table.insert(icons[name], {x + 8, y + 8})
        end
    end
end
local gl = setmetatable({
    GetViewSizes = function() return viewX, viewY end,
    GetTextWidth = function(s) return #s * 0.6 end,
    GetTextHeight = function() return 1, 0, 1 end,
    CreateList = function(fn) builds = builds + 1 fn() return builds end,
    BeginEnd = function(_, _, x, y) if x then iconRect(x, y) end end,
    Texture = function(path)
        texture = path
        if path then factions[path] = true end
    end,
    Text = function(s, x, y, size, align)
        assert(type(size) == "number" and size > 0)
        label = s
        local width = #tostring(s) * size * 0.6
        if align:find("r") then x = x - width end
        labels[s] = {left=x, right=x+width, y=y, size=size}
    end,
}, {__index = function() return noop end})
local widget, WG = {}, {}
local env = setmetatable({
    WG = WG, widget = widget, widgetHandler = {RegisterGlobal = noop},
    gl = gl, GL = {}, UnitDefNames = {armcom = {id = 1}, corcom = {id = 2}, tllcom = {id = 3}},
    Spring = setmetatable({
        GetSpectatingState = function() return spectating, spectating end,
        GetSideData = function()
            return {{sideName="arm", startUnit="armcom"}, {sideName="tll", startUnit="tllcom"}}
        end,
        GetTeamRulesParam = function(teamID, key)
            if teamID == 1 and key == "startUnit" then return 3 end
        end,
        GetTeamUnitCount = function() return 1250 end,
        GetTeamMaxUnits = function() return 1500 end,
        GetFPS = function() return 1024 end,
        GetGameSpeed = function() return 1, 1 end,
        GetAllyTeamList = function() return {0, 1, 2} end,
        GetPlayerList = players, GetTeamList = teams, GetPlayerInfo = player, GetTeamInfo = team,
        GetAIInfo = function(id) return id, id == 1 and "Ally" or "Enemy", 0, "TechAI", "", {} end,
        GetTeamColor = function() return 1, 1, 1 end,
        GetMyPlayerID = zero, GetLocalPlayerID = zero, GetMyTeamID = zero,
        GetLocalTeamID = zero, GetLocalAllyTeamID = zero, GetGameSeconds = zero,
        GetGameFrame = function() return 90 end,
        GetMouseState = function() return mouseX, mouseY end,
        GetModOptions = function() return {} end,
        GetConfigFloat = function(k, default) return k == "TechaHUDScale" and factor or default end,
        GetTeamResources = function(id, kind)
            return id == 0 and stock[kind] or received, 1170, 0, 0, 0, threshold
        end,
        AreTeamsAllied = function(a,b) return a < 2 and b < 2 end,
        GetSelectedUnits = function() return {42} end,
        ShareResources = function(...) sent[#sent+1] = {...} end,
        SendCommands = function(s) messages[#messages+1] = s end,
    }, {__index = function() return noop end}),
    VFS = {},
}, {__index = _G})
env.VFS.Include = function(path)
    return setfenv(assert(loadfile(path:gsub("LuaUI/Widgets", "luaui/widgets"))), env)()
end
setfenv(assert(loadfile("luaui/widgets/gui_advplayerslist.lua")), env)()
-- A previously docked 1080p configuration with old inner margins.
widget:SetConfigData({
    expandLeft=true, expandDown=false, widgetRight=1910, widgetRelRight=10,
    widgetPosY=13, vsx=1920, vsy=1080, specListShow=true,
})
widget:Initialize()
widget:DrawScreen()
assert(labels["AI: Ally"] and labels["AI: Enemy"] and labels.Player7, "AI and spectator names must be visible")
assert(#icons.energy == 2, "show a single interactive share row per team")
local _, left, bottom, _, scale = unpack(WG.advplayerlist_api.GetPosition())
local originX, originY = left + 7 * scale, bottom + 7 * scale
local function iconPoint(kind, row)
    local pt = icons[kind][row]
    local x = math.floor(originX + (pt[1] - originX) * scale + 0.5)
    local y = math.floor(originY + (pt[2] - originY) * scale + 0.5)
    return x, y
end
local function press(kind, row)
    local x, y = iconPoint(kind, row)
    assert(widget:MousePress(x, y, 1))
    return x, y
end

local x,y = press("energy", 2)
widget:MouseMove(x, y + 13*scale, 0, 13*scale, 1)
widget:DrawScreen()
assert(label == "260", "first movement should show a nonzero amount")
stock.energy = 900
widget:MouseRelease(x, y + 13*scale, 1)
assert(#sent == 1 and sent[1][1] == 1 and sent[1][2] == "energy" and sent[1][3] == 260)
x,y = press("metal", 2)
widget:MouseRelease(x, y + 50*scale, 1)
assert(#sent == 2 and sent[2][2] == "metal" and sent[2][3] == 390)
x,y = press("energy", 1)
widget:MouseRelease(x, y, 1)
assert(messages[#messages] == "say a: I need Energy!")
x,y = press("metal", 1)
widget:MouseRelease(x, y + 13*scale, 1)
assert(messages[#messages] == "say a: I need 260 Metal!" and #sent == 2)
-- Clamp to the ally's threshold, and never send a negative or zero share.
received, threshold = 550, 0.5
x,y = press("energy", 2)
widget:MouseMove(x, y + 40*scale)
widget:DrawScreen()
assert(label == "35")
widget:MouseRelease(x, y + 40*scale, 1)
assert(#sent == 3 and sent[3][3] == 35)
received = 600
x,y = press("metal", 2)
widget:MouseRelease(x, y + 40*scale, 1)
assert(#sent == 3)
received = 0
x,y = press("metal", 2)
widget:MouseMove(x, y + 40*scale)
stock.metal = 25
widget:MouseRelease(x, y + 40*scale, 1)
assert(#sent == 4 and sent[4][3] == 25)

-- Clicks on two different teams must never give away the selection.
for _, row in ipairs({1, 2}) do
    x,y = press("units", row)
    widget:MouseRelease(x, y, 1)
end
assert(#sent == 4)
x,y = press("units", 2)
widget:MouseRelease(x, y, 1)
assert(#sent == 5 and sent[5][1] == 1 and sent[5][2] == "units")

-- Live scaling must move input targets, status and eraser together.
local function companion(file)
    local w = {}
    local context = setmetatable({widget=w}, {__index=env})
    setfenv(assert(loadfile("luaui/widgets/" .. file .. ".lua")), context)()
    if w.Initialize then w:Initialize() end
    return w
end
local status = companion("gui_advplayerslist_displayinfo")
local eraser = companion("gui_clearmapmarks")
local function resize(f)
    factor, viewX, viewY = f, 1920, 1080
    icons, labels = {}, {}
    local before = builds
    status:ViewResize(viewX, viewY)
    eraser:ViewResize(viewX, viewY)
    widget:ViewResize(viewX, viewY)
    assert(before == builds, "a slider event eagerly rebuilt display lists")
    widget:DrawScreen()
    status:DrawScreen()
    eraser:DrawScreen()

    local top, right
    top, left, bottom, right, scale = unpack(WG.advplayerlist_api.GetPosition())
    originX, originY = left + 7 * scale, bottom + 7 * scale
    local strip = WG.displayinfo.GetPosition()
    assert(math.abs(bottom) < 0.01 and math.abs(right - viewX) < 0.01, "lost bottom-right anchor")
    assert(strip[2] == left and strip[3] == top and strip[4] == right)
    assert(labels["00:00"].right < labels.Speed.left and labels["1.00x"].right < labels.FPS.left)
    assert(labels["1024"].right < right, "four-digit FPS clipped")
    assert(eraser:MousePress(left - 15*scale, bottom + 15*scale, 1))
    before = builds
    for _ = 1, 60 do
        widget:DrawScreen()
        status:Update(1/60)
        status:DrawScreen()
        eraser:DrawScreen()
    end
    assert(builds == before, "unchanged roster or status rebuilt while idle")
    return right - left
end

env.FpsEvent(0, 999)
widget:Update(1)
local full = resize(1)
assert(full <= 340, "unnecessarily wide roster for short player names")
assert(labels.Player0.right < labels["1250/1500"].left and labels["1250/1500"].right < labels["999"].left)
assert(labels["999"].y == labels.Player0.y and labels["999"].size == 12 * 0.8,
    "three-digit FPS should align with the player name at full stat size")
-- Moving over one share button must only build its tooltip once.
local hovered = builds
mouseX, mouseY = iconPoint("energy", 2)
for i = 1, 5 do
    mouseX = mouseX + 1
    widget:DrawScreen()
end
assert(labels["Drag up to share Energy"] and builds == hovered + 1)
mouseX, mouseY = 0, 0
widget:DrawScreen()
assert(builds == hovered + 1, "leaving a tooltip invalidated the roster")
local mini = resize(0.50)
assert(math.abs(mini / full - 0.50) < 0.001)
for _, kind in ipairs({"energy", "metal"}) do
    x,y = press(kind, 2)
    widget:MouseRelease(x, y + 40 * scale, 1)
    assert(sent[#sent][1] == 1 and sent[#sent][2] == kind)
end
assert(#sent == 7, "50% share buttons must still target the ally")
assert(math.abs(resize(1) - full) < 0.01, "scale drift after round trip")

-- Real lobby data can include a flag and a long name. The counter must
-- retain room, and a spectator should never get resource transfer controls.
country, localName = "US", "LongPlayerName0123456789"
widget:SetConfigData({m_active_Table={side=true}})
widget:Initialize()
widget:Update(1)
resize(1)
assert(factions["LuaUI/Images/arm.png"] and factions["LuaUI/Images/tll.png"],
    "use the chosen faction and fall back to the lobby side")
assert(labels[localName].right < labels["1250/1500"].left)
spectating = true
widget:Initialize()
resize(0.50)
assert(not icons.energy and not labels["1250/1500"] and labels.Player7)
-- A deliberate one-pixel offset saved by the new layout must survive reload.
local moved = widget:GetConfigData()
moved.widgetPosY = moved.widgetPosY + 1
moved.widgetRelRight = moved.widgetRelRight + 1
widget:SetConfigData(moved)
widget:Initialize()
local p = WG.advplayerlist_api.GetPosition()
assert(math.abs(p[3] - 1) < 0.01 and math.abs(p[4] - viewX + 1) < 0.01)
print("Classic roster sharing, scale, status and cache reuse passed")
