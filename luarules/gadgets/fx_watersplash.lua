
function gadget:GetInfo()
  return {
    name      = "Watereffects",
    desc      = "Spawns splash effect",
    version   = "1.1",
    author    = "Jools ,Nixtux",
    date      = "April,2012",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true,  --  loaded by default?
  }
end

if not gadgetHandler:IsSyncedCode() then return end

local abs = math.abs
local GetGroundHeight = Spring.GetGroundHeight
local GetGroundBlocked = Spring.GetGroundBlocked
local SpawnCEG = Spring.SpawnCEG
local splashes = {}

local function splashEffect(radius)
    if radius < 8 then return end
    if radius < 16 then return "Watersplash_Extrasmall" end
    if radius < 48 then return "Watersplash_Small" end
    if radius < 64 then return "Watersplash_Large" end
    if radius < 300 then return "Watersplash_Extralarge" end
end

function gadget:Initialize()
    local excludedTypes, excludedNames = VFS.Include("LuaRules/Configs/fx_watersplash_config.lua")
    for id, def in pairs(WeaponDefs) do
        local area = def.damageAreaOfEffect
        if area and area > 8 and not excludedTypes[def.type] then
            -- Explosion subscriptions are shared with other gadgets.
            Script.SetWatchExplosion(id, true)
            local radius = area / 2
            local effect = splashEffect(radius)
            if effect and not excludedNames[def.name] then
                splashes[id] = {radius = radius, effect = effect}
            end
        end
    end
end

function gadget:Explosion(weaponID, x, y, z)
    local splash = splashes[weaponID]
    if splash and abs(y) <= splash.radius and GetGroundHeight(x,z) < 0 and not GetGroundBlocked(x,z) then
        SpawnCEG(splash.effect, x, 0, z)
    end
    return false
end