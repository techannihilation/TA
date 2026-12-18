-- Run from the repository root with lua5.1 tests/loading/run.lua.
local function loadIn(path, env)
    return setfenv(assert(loadfile(path)), setmetatable(env, {__index = _G}))()
end

-- QTPFS workers take the most expensive footprints first, with stable ties.
local defs = dofile("gamedata/movedefs.lua")
local seen = {}
for i, def in ipairs(defs) do
    assert(not seen[def.name], "duplicate movement class")
    seen[def.name] = true
    if i > 1 then
        local prev = defs[i - 1]
        local a, b = prev.footprintx * prev.footprintz, def.footprintx * def.footprintz
        assert(a > b or (a == b and prev.name < def.name), "movement layer order")
    end
end

-- Only the 2026 startup atlas can supply textures for zoomed-out icons.
-- Keep runtime registration on 2025 so its built-in radar dot stays intact.
local function checkIcons(version)
    local legacy = version == "2025.06.05"
    local env = {
        Engine = {version = version}, VFS = {Include = dofile},
        gadget = {}, gadgetHandler = {IsSyncedCode = function() return false end},
        UnitDefs = {{name = "armcom"}, {name = "armwin"}},
        UnitDefNames = setmetatable({}, {__index = function(_, name) return {id = name} end}),
    }
    local icons = loadIn("gamedata/icontypes.lua", env)
    assert((next(icons) == nil) == legacy, "wrong startup icons for " .. version)
    local assigned = {}
    env.Spring = {
        AddUnitIcon = function(name, bitmap, size)
            assert(legacy, "runtime registration bypasses the 2026 icon atlas")
            icons[name] = {bitmap = bitmap, size = size}
        end,
        SetUnitDefIcon = function(id, name)
            assert(icons[name], "unregistered icon " .. name)
            assigned[id] = name
        end,
    }
    loadIn("luarules/gadgets/unit_customicons.lua", env)
    env.gadget:Initialize()
    assert(assigned[1] == "armcom.user" and assigned[2] == "e.user")
    assert(assigned.armfav == "tiny-sphere.user" and icons["blank.user"].size == 0)
    for _, icon in pairs(icons) do
        assert(io.open(icon.bitmap, "rb")):close()
    end
end
checkIcons("2025.06.05")
checkIcons("2026.11.10")

-- Discovery of an inactive gadget must not need the unit or feature tables.
local updated
local env = {
    gadget = {}, gadgetHandler = {IsSyncedCode = function() return true end},
    Spring = {
        GetUnitDefID = function() return 1 end,
        GetFeatureResources = function() return 0, 0, 0, 0, 0.75 end,
        SetFeatureReclaim = function(_, amount) updated = amount end,
    },
}
loadIn("luarules/gadgets/unit_reclaim_fix.lua", env)
assert(env.gadget:GetInfo().enabled == false)
env.UnitDefs = {{reclaimSpeed = 30}}
env.FeatureDefs = {{metal = 100, energy = 0, reclaimTime = 100}}
env.gadget:Initialize()
env.gadget:AllowFeatureBuildStep(7, 0, 9, 1, -0.01)
assert(math.abs(updated - 0.7045) < 1e-8, "enabled reclaim calculation")

-- The first selection can include pictures that have never been rendered.
local selection, warmed, drawn, pictures = {}, {}, {}, 0
local recording = false
local function noop() end
local gl = setmetatable({
    GetTextWidth = function(s) return #s * 0.5 end,
    TextureInfo = function(name)
        assert(not recording, "picture first loaded while recording a display list")
        warmed[name] = true
    end,
    Texture = function(name)
        if name then
            assert(warmed[name], "uninitialized picture " .. name)
            drawn[#drawn + 1] = name
        end
        return true
    end,
    TexRect = function(x, y, right, top)
        -- 57 pixel cells previously had a six pixel frame on each side.
        assert(math.abs(right - x - 53.4) < 0.001 and math.abs(top - y - 53.4) < 0.001)
        pictures = pictures + 1
    end,
    CreateList = function(draw)
        recording = true
        draw()
        recording = false
        return 1
    end,
}, {__index = function() return noop end})
local widget = {}
local selectionEnv = {
    widget = widget, gl = gl, GL = {}, WG = {}, include = noop, LUAUI_DIRNAME = "LuaUI/",
    widgetHandler = {GetViewSizes = function() return 1440, 900 end},
    Spring = {
        GetConfigFloat = function(_, default) return default end,
        IsGUIHidden = function() return false end,
        GetMouseState = function() return 0, 0 end,
        GetSelectedUnitsCount = function() return #selection end,
        GetSelectedUnitsCounts = function()
            local counts, n = {}, 0
            for _, id in ipairs(selection) do
                if not counts[id] then n = n + 1 end
                counts[id] = (counts[id] or 0) + 1
            end
            return counts, n
        end,
    },
}
selectionEnv.VFS = {Include = function(path)
    assert(path == "LuaUI/Widgets/Include/Classic.lua")
    return loadIn("luaui/widgets/Include/Classic.lua", selectionEnv)
end}
loadIn("luaui/widgets/gui_selected_units_buttons.lua", selectionEnv)
widget:Initialize()
widget:DrawScreen()
assert(next(warmed) == nil, "unnecessary startup pictures")
selection = {42, 3, 42}
-- Headless Recoil returns 0 without running the display-list callback.
local createList = gl.CreateList
gl.CreateList = function() return 0 end
widget:SelectionChanged()
widget:Update(0.1)
assert(not widget:IsAbove(720, 10), "no hit target without a display list")
widget:DrawScreen()
assert(not widget:IsAbove(720, 10), "headless selection should not capture input")
gl.CreateList = createList
widget:SelectionChanged()
widget:Update(0.1)
widget:DrawScreen()
assert(pictures == 2 and table.concat(drawn, ",") == "#3,#42", "one button per selected type")
assert(widget:IsAbove(720, 10), "missing selection hit target")
selection = {}
widget:SelectionChanged()
assert(not widget:IsAbove(720, 10), "stale buttons after deselection")
print("Loading regression checks passed")
