-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

function gadget:GetInfo()
  return {
    name      = "Stun Metal Storage",
    desc      = "Makes stunned storage drop capactiy",
    author    = "Nixtux",
    date      = "June 15, 2014",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

if (not gadgetHandler:IsSyncedCode()) then
	return false
end

-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

local storageDefs = {
  --Arm
  [ UnitDefNames['armmstor'].id ] = true,
  [ UnitDefNames['armuwadvms'].id ] = true,
  [ UnitDefNames['arm_emstor'].id ] = true,
  ---Core
  [ UnitDefNames['cormstor'].id ] = true,
  [ UnitDefNames['coruwadvms'].id ] = true,
  [ UnitDefNames['corsms'].id ] = true,
  --The Lost Legacy
  [ UnitDefNames['tllmstor'].id ] = true,
  [ UnitDefNames['tllemstor'].id ] = true,
  [ UnitDefNames['tllemstor1'].id ] = true,
  --Talon
  [ UnitDefNames['talon_mstor'].id ] = true,
  [ UnitDefNames['talon_amstor'].id ] = true,
  [ UnitDefNames['talon_emstor'].id ] = true,
  --Gok
  [ UnitDefNames['gok_mstor'].id ] = true,
  [ UnitDefNames['gok_amstor'].id ] = true,
  [ UnitDefNames['gok_emstor'].id ] = true,
  --Rumad
  [ UnitDefNames['rumad_mstor'].id ] = true,
  [ UnitDefNames['rumad_amstor'].id ] = true,
  [ UnitDefNames['rumad_emstor'].id ] = true,
 }

-- Recoil transfers and removes the unit's current storage automatically.
-- Change the unit contribution so transfers and deaths require no team ledger.
function gadget:UnitStunned(id, defID, team, stunned)
    if not storageDefs[defID] or Spring.GetUnitIsBeingBuilt(id) then return end
    local def = UnitDefs[defID]
    Spring.SetUnitStorage(id, "m", stunned and 0 or def.metalStorage)
    if stunned then
        local metal, limit = Spring.GetTeamResources(team, "metal")
        if metal > limit then
            Spring.SetTeamResource(team, "m", limit)
            local x, y, z = Spring.GetUnitPosition(id)
            Spring.SpawnCEG("METAL_STORAGE_LEAK", x, y + def.height * 0.7, z)
        end
    end
end

function gadget:UnitFinished(id, defID, team)
    if storageDefs[defID] then
        local _, stunned = Spring.GetUnitIsStunned(id)
        self:UnitStunned(id, defID, team, stunned)
    end
end

function gadget:Initialize()
    if Spring.GetGameFrame() <= 0 then return end
    for _, id in ipairs(Spring.GetAllUnits()) do
        self:UnitFinished(id, Spring.GetUnitDefID(id), Spring.GetUnitTeam(id))
    end
end
