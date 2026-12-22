-- Run from the repository root with lua5.1 tests/loading/run.lua.
local function loadIn(path, env)
    return setfenv(assert(loadfile(path)), setmetatable(env, {__index = _G}))()
end

-- The loading screen must leave saved graphics settings alone.
local graphics = {GroundDetail=90, GrassDetail=5, GroundDecals=1, MSAALevel=4}
loadIn("luaintro/springconfig.lua", {Spring = {
    GetConfigInt = function(key, default) return graphics[key] or default end,
    SetConfigInt = function(key) assert(graphics[key] == nil, "startup overwrote " .. key) end,
    SetConfigFloat = function() end,
}})

-- Reject unsupported engines before parsing any game definitions.
local function checkRelease(version, supported)
    local major, minor, patch = version:match("^(%d+)%.(%d+)%.(%d+)")
    local loaded = 0
    local ok, result = pcall(loadIn, "gamedata/defs.lua", {
        Engine = {
            version = version, versionMajor = major,
            versionMinor = minor, versionPatchSet = patch,
        },
        Spring = {TimeCheck = function(_, load) load() end},
        VFS = {
            Include = function() loaded = loaded + 1 return {} end,
            FileExists = function() return false end,
        },
    })
    if supported then
        assert(ok and result.unitdefs and loaded == 5, tostring(result))
    else
        assert(not ok and loaded == 0 and result:find("requires Recoil 2026.11.10", 1, true), version)
    end
end
checkRelease("2025.12.31", false)
checkRelease("2026.10.31", false)
checkRelease("2026.11.09", false)
checkRelease("2026.11.10", true)
checkRelease("2026.11.10-7-g123456", true)
checkRelease("2026.11.11", true)
checkRelease("2026.12.01", true)
checkRelease("2027.01.01", true)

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

-- Strategic icons must all be in the startup atlas before unit assignment.
do
    local icons = dofile("gamedata/icontypes.lua")
    local env = {
        gadget = {}, gadgetHandler = {IsSyncedCode = function() return false end},
        UnitDefs = {{name = "armcom"}, {name = "armwin"}},
        UnitDefNames = setmetatable({}, {__index = function(_, name) return {id = name} end}),
    }
    local assigned = {}
    env.Spring = {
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
        -- 46 pixel selection cells have a 1.5 pixel frame on each side.
        assert(math.abs(right - x - 43) < 0.001 and math.abs(top - y - 43) < 0.001)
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
