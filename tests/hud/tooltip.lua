-- Run with lua5.1 tests/hud/tooltip.lua from the game root.
local function noop() end
local function one() return 1 end
local function screen() return 1600, 900 end
local widget, labels, hovered, builds = {}, {}, nil, 0
local batching, submissions = false, 0
local frame, reads, production = 0, 0, {}
local healthReads, xp, ranges, teams = 0, {}, {}, {}
local armor, built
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
            labels[s] = {x=x, y=y, size=size, width=#s * 0.53 * size}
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
        GetGameFrame = function() return frame end,
        GetUnitResources = function(id)
            reads = reads + 1
            if production[id] then return unpack(production[id]) end
        end,
        TraceScreenRay = function() if hovered then return "unit", hovered end end,
        GetUnitDefID = one,
        GetUnitTeam = function(id) return teams[id] or 1 end,
        GetTeamInfo = function() return 1, 0 end,
        GetTeamColor = function() return 0, 1, 1 end,
        GetPlayerInfo = function() return "Player" end,
        GetUnitHealth = function()
            healthReads = healthReads + 1
            return 1510, 1510, 0, 0, built or 1
        end,
        GetUnitArmored = function() return armor, 0.25 end,
        GetUnitExperience = function(id) return xp[id] or 0 end,
        GetUnitMaxRange = function(id) return ranges[id] or 350 end,
        GetUnitCosts = function(id)
            if id == 101 then return 3000, 10, 20 end
            return 3000, 215, 1945
        end,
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
armor = false
draw()
assert(labels["If armored +300%  6040 HP"] and labels["XP  0.00      Cost  247      Range  350"])
armor = true
draw()
assert(labels["Armor +300%  6040 HP"])
built = 0.5
draw()
assert(labels["Built  50%"] and labels["XP  0.00      Cost  247      Range  350"])
built = nil
env.Spring.GetUnitArmored = noop
local role = draw()
assert(role.y == labels.Stumpy.y and labels.Stumpy.x + labels.Stumpy.width < role.x)
assert(role.x + role.width < labels.Player.x - labels.Player.width and labels["1510 / 1510"])
local before = builds
draw()
assert(builds == before, "unchanged unit rebuilt its panel")
local function resources(cost, make, use)
    return labels[cost .. "   \255\151\243\132+" .. make .. "  \255\255\132\116" .. use]
end
xp[42], xp[43], ranges[43] = 0.25, 0.75, 1200
widget:SelectionChanged({42, 43})
draw()
assert(labels["3020 / 3020"] and labels["2 x Stumpy"])
assert(labels.Player and labels["XP  0.50      Cost  495      Range  1200"])
assert(resources("430", "0", "0") and resources("3890", "0", "0"))
local units = {}
for i = 1, 100 do
    units[i] = i
    production[i] = {0, 0, 12.25, 0}
end
env.Spring.GetSelectedUnitsCounts = function() return {100}, 1 end
widget:SelectionChanged(units)
reads, healthReads = 0, 0
draw()
assert(labels["151000 / 151000"] and labels["100 x Stumpy"])
assert(resources("194.5k", "1225", "0") and resources("21.5k", "0", "0"))
frame = 14
draw()
assert(reads == 100 and healthReads == 100, "repeated large selection scan within one update interval")
frame, production[1] = 15, {0, 0, 0, 0}
draw()
assert(reads == 200 and resources("194.5k", "1212.8", "0"), "stale wind output")
env.UnitDefs[2] = {metalCost=10, energyCost=20}
env.Spring.GetSelectedUnitsCounts = function() return {2, 1}, 2 end
production[1], production[2] = {1.25, 0, 0, 5}, {0.25, 1, 12, 0}
teams[2] = 2
widget:SelectionChanged({1, 2, 101})
widget:Update(0.1)
widget:DrawScreen()
assert(labels["Multiple teams"] and labels["2 unit types"] and labels["3 units"])
assert(resources("440", "1.5", "-1") and resources("3910", "12", "-5"),
    "mixed selection must sum production and use separately and skip unavailable data")
hovered = 44
def.humanName, def.tooltip = "Floating Targeting Facility", "Enhanced Radar Targeting"
role = draw()
assert(role.y < labels[def.humanName].y and role.y > labels["1510 / 1510"].y)
env.WG.hoverID = -1
draw()
assert(not labels["1510 / 1510"], "build preview kept the previous health bar")

-- The Extend instruction must stay readable, including next to a morph icon.
local instruction = "Click two ground points, move perpendicular to copy the terrain profile, then click to confirm"
local tip = instruction
env.WG.Red = {GetSetTooltip = function() return tip end}
env.WG.hoverID = 39735
local function checkInstruction(x)
    widget:Update(0.1)
    widget:DrawScreen()
    local rows = {}
    for label, pos in pairs(labels) do
        assert(pos.x == x and pos.x + pos.width <= 247 and pos.size == 10)
        assert(pos.y >= 5 and pos.y <= 69)
        rows[#rows + 1] = label
    end
    table.sort(rows, function(a, b) return labels[a].y > labels[b].y end)
    assert(#rows > 1 and table.concat(rows, " ") == instruction, "lost or shrunk instruction")
end
checkInstruction(8)
before = builds
checkInstruction(8)
assert(builds == before, "unchanged instructions should reuse the cached panel")
tip = "UnitDefID 1\n" .. instruction
checkInstruction(73)
widget:Shutdown()
print("Classic unit descriptions, health bars and command wrapping passed")
