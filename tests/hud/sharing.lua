-- Exercise the real Classic roster with two allied teams and a neutral Gaia.
local function noop() end
local function zero() return 0 end
local function teams(ally) return ally and {0, 1} or {0, 1, 2} end
local function players(team)
    if not team or team == -1 then return {0, 3, 7} end
    return team == 0 and {0, 3} or {}
end
local function player(id)
    if id ~= 0 and id ~= 3 and id ~= 7 then return end
    return "Player" .. id, true, id == 7, 0, 0, 0, 0, "US", 0, false, {}
end
local function team(id) return id, 0, false, id == 1, "arm", id == 2 and 1 or 0 end
local received, threshold = 0, 1
local stock = {energy = 780, metal = 390}
local sent, messages, icons = {}, {}, {}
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
    GetViewSizes = function() return 1024, 576 end,
    GetTextWidth = function(s) return #s * 0.6 end,
    GetTextHeight = function() return 1, 0, 1 end,
    CreateList = function(fn) fn() return 1 end,
    BeginEnd = function(_, _, x, y) if x then iconRect(x, y) end end,
    Texture = function(path) texture = path end,
    Text = function(s, x, y, size)
        assert(type(size) == "number" and size > 0)
        label = s
        labels[s] = true
    end,
}, {__index = function() return noop end})
local widget, WG = {}, {}
local env = setmetatable({
    WG = WG, widget = widget, widgetHandler = {RegisterGlobal = noop},
    gl = gl, GL = {}, UnitDefNames = {armcom = {id = 1}, corcom = {id = 2}},
    Spring = setmetatable({
        GetSpectatingState = function() return false, false end,
        GetAllyTeamList = function() return {0, 1} end,
        GetPlayerList = players, GetTeamList = teams, GetPlayerInfo = player, GetTeamInfo = team,
        GetAIInfo = function() return 0, "Ally", 0, "TechAI", "", {} end,
        GetTeamColor = function() return 1, 1, 1 end,
        GetMyPlayerID = zero, GetLocalPlayerID = zero, GetMyTeamID = zero,
        GetLocalTeamID = zero, GetLocalAllyTeamID = zero, GetGameSeconds = zero,
        GetGameFrame = function() return 90 end,
        GetMouseState = function() return 0, 0 end,
        GetModOptions = function() return {} end,
        GetConfigFloat = function(_, default) return default end,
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
widget:Initialize()
widget:DrawScreen()
assert(labels["AI: Ally"] and labels.Player7, "AI and spectator names must be visible")
assert(#icons.energy == 2, "show a single interactive share row per team")
local _, left, bottom, _, scale = unpack(WG.advplayerlist_api.GetPosition())
local originX, originY = left + 7 * scale, bottom + 7 * scale
local function press(kind, row)
    local pt = icons[kind][row]
    local x = math.floor(originX + (pt[1] - originX) * scale + 0.5)
    local y = math.floor(originY + (pt[2] - originY) * scale + 0.5)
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
print("Classic roster sharing passed")
