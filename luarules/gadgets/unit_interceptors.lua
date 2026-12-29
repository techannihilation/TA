function gadget:GetInfo()
  return {
    name = "Don't target flyover nukes",
    desc = "bla",
    author = "ashdnazg + [teh]decay",
    date = "Too late",
    license = "GNU GPL, v2 or later",
    layer = 0,
    enabled = true
  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
if not gadgetHandler:IsSyncedCode() then return false end

local coverage = {}

function gadget:Initialize()
    -- Recoil passes the weapon slot, not the weapon definition ID.
    for defID, def in pairs(UnitDefs) do
        for slot, mounted in ipairs(def.weapons) do
            local id = mounted.weaponDef
            local weapon = WeaponDefs[id]
            if weapon.interceptor > 0 and weapon.interceptor ~= 16 then
                coverage[defID] = coverage[defID] or {}
                coverage[defID][slot] = weapon.coverageRange ^ 2
                Script.SetWatchAllowTarget(id, true)
            end
        end
    end
end

local function targetPosition(projectile)
    local kind, target = Spring.GetProjectileTarget(projectile)
    if kind == string.byte("g") then return target[1], target[2], target[3] end
    if kind == string.byte("u") then return Spring.GetUnitPosition(target) end
    if kind == string.byte("f") then return Spring.GetFeaturePosition(target) end
    if kind == string.byte("p") then return Spring.GetProjectilePosition(target) end
end

function gadget:AllowWeaponInterceptTarget(unit, slot, projectile)
    local slots = coverage[Spring.GetUnitDefID(unit)]
    local radiusSq = slots and slots[slot]
    if not radiusSq then return true end
    local x, _, z = Spring.GetUnitPosition(unit)
    local tx, _, tz = targetPosition(projectile)
    if not x or not tx then return false end
    local dx, dz = x - tx, z - tz
    return dx * dx + dz * dz < radiusSq
end
