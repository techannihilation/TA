-- Run with lua5.1 tests/hud/tooltip.lua from the game root.
local function noop() end
local function one() return 1 end
local function screen() return 1600, 900 end
local widget, labels, hovered, builds = {}, {}, nil, 0
local batching, submissions = false, 0
local def = {humanName = "Stumpy", tooltip = "Medium Assault Tank", metalCost = 215,
    energyCost = 1945, health = 1510, buildTime = 3000, maxWeaponRange = 350}
local env = setmetatable({
    widget = widget, WG = {}, GL = {}, VFS = {}, UnitDefs = {def},
    gl = setmetatable({
        GetTextWidth = function(s) return #s * 0.53 end,
        BeginText = function() assert(not batching) batching = true end,
        EndText = function() assert(batching) batching, submissions = false, submissions + 1 end,
        PopMatrix = function() assert(not batching, "flush text before leaving the tooltip transform") end,
        Text = function(s, x, y, size)
            assert(batching)
            labels[s] = {x=x, y=y, width=#s * 0.53 * size}
        end,
        CreateList = function(draw)
            labels, builds = {}, builds + 1
            draw()
            return builds
        end,
    }, {__index = function() return noop end}),
    Spring = setmetatable({
        GetConfigFloat = function(_, default) return default end,
        GetViewGeometry = screen, GetMouseState = screen,
        GetSelectedUnits = function() return {42} end,
        GetSelectedUnitsCounts = function() return {2}, 1 end,
        TraceScreenRay = function() if hovered then return "unit", hovered end end,
        GetUnitDefID = one, GetUnitTeam = one,
        GetTeamInfo = function() return 1, 0 end,
        GetTeamColor = function() return 0, 1, 1 end,
        GetPlayerInfo = function() return "Player" end,
        GetUnitHealth = function() return 1510, 1510 end,
    }, {__index = function() return noop end}),
}, {__index = _G})
env.VFS.Include = function()
    return setfenv(assert(loadfile("luaui/widgets/Include/Classic.lua")), env)()
end
setfenv(assert(loadfile("luaui/widgets/gui_red_tooltip.lua")), env)()
local function draw()
    widget:Update(0.1)
    widget:DrawScreen()
    assert(submissions == builds, "one text batch per tooltip rebuild")
    return assert(labels[def.tooltip], "missing unit description")
end
widget:Initialize()
local role = draw()
assert(role.y == labels.Stumpy.y and labels.Stumpy.x + labels.Stumpy.width < role.x)
assert(role.x + role.width < labels.Player.x - labels.Player.width and labels["1510 / 1510"])
draw()
assert(builds == 1, "unchanged unit rebuilt its panel")
widget:SelectionChanged({42, 43})
draw()
assert(labels["3020 / 3020"] and labels["2 x Stumpy"])
hovered = 44
def.humanName, def.tooltip = "Floating Targeting Facility", "Enhanced Radar Targeting"
role = draw()
assert(role.y < labels[def.humanName].y and role.y > labels["1510 / 1510"].y)
env.WG.hoverID = -1
draw()
assert(not labels["1510 / 1510"], "build preview kept the previous health bar")
widget:Shutdown()
print("Classic unit descriptions and health bars passed")
