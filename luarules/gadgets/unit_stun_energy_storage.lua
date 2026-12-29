-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

function gadget:GetInfo()
  return {
    name      = "Stun Energy Storage",
    desc      = "Makes stunned storage leak/use energy",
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
  [ UnitDefNames['armestor'].id ] = true,
  [ UnitDefNames['armuwadves'].id ] = true,
  [ UnitDefNames['armses'].id ] = true,
  --Core
  [ UnitDefNames['corestor'].id ] = true,
  [ UnitDefNames['coruwadves'].id ] = true,
  [ UnitDefNames['corses'].id ] = true,
  --The Lost Legacy
  [ UnitDefNames['tllestor'].id ] = true,
  [ UnitDefNames['tllemstor'].id ] = true,
  [ UnitDefNames['tllemstor1'].id ] = true,
  --Talon
  [ UnitDefNames['talon_estor'].id ] = true,
  [ UnitDefNames['talon_aestor'].id ] = true,
  [ UnitDefNames['talon_eestor'].id ] = true,
  --Gok
  [ UnitDefNames['gok_estor'].id ] = true,
  [ UnitDefNames['gok_aestor'].id ] = true,
  [ UnitDefNames['gok_eestor'].id ] = true,
  --Rumad
  [ UnitDefNames['rumad_estor'].id ] = true,
  [ UnitDefNames['rumad_aestor'].id ] = true,
  [ UnitDefNames['rumad_eestor'].id ] = true,
 }

local leakDefs = {}
local storageTeams = {}
local disabled = {}

function gadget:GameFrame(n)
  if (n+18) % 30 ~= 0 or not next(disabled) then return end
  -- Keep the original drain order when the team cannot pay every penalty.
  for unitID, teamID in pairs(storageTeams) do
    local def = disabled[unitID]
    if def then
      local x, y, z = Spring.GetUnitPosition(unitID)
      Spring.SpawnCEG("ENERGY_STORAGE_LEAK", x, y + def.height, z, 0, 0, 0)
      Spring.UseTeamResource(teamID, "energy", def.penalty)
    end
  end
end

local function SetupUnit(unitID, unitDefID, unitTeam)
  if not storageDefs[unitDefID] then return end
  -- Reading height loads the model. Only do it once for storage types in use.
  if not leakDefs[unitDefID] then
    local def = UnitDefs[unitDefID]
    local height = def.height
    if not height then return end
    leakDefs[unitDefID] = {height = height * 0.40, penalty = def.energyStorage * 0.05}
  end
  storageTeams[unitID] = unitTeam
  disabled[unitID] = Spring.GetUnitIsStunned(unitID) and leakDefs[unitDefID] or nil
end

function gadget:Initialize()
  if Spring.GetGameFrame() <= 0 then return end
  for _, unitID in ipairs(Spring.GetAllUnits()) do
    local unitDefID = Spring.GetUnitDefID(unitID)
    if storageDefs[unitDefID] and not Spring.GetUnitIsBeingBuilt(unitID) then
      SetupUnit(unitID, unitDefID, Spring.GetUnitTeam(unitID))
    end
  end
end

function gadget:UnitFinished(unitID, unitDefID, unitTeam)
  SetupUnit(unitID, unitDefID, unitTeam)
end

function gadget:UnitGiven(unitID, unitDefID, newTeam, oldTeam)
  SetupUnit(unitID, unitDefID, newTeam)
end

-- The first result of GetUnitIsStunned also includes unfinished units.
function gadget:UnitStunned(unitID, unitDefID, unitTeam, stunned)
  if storageTeams[unitID] then
    disabled[unitID] = (stunned or Spring.GetUnitIsBeingBuilt(unitID)) and leakDefs[unitDefID] or nil
  end
end

function gadget:UnitReverseBuilt(unitID, unitDefID)
  if storageTeams[unitID] then
    disabled[unitID] = leakDefs[unitDefID]
  end
end

function gadget:UnitDestroyed(unitID)
  if storageTeams[unitID] then
    storageTeams[unitID] = nil
    disabled[unitID] = nil
  end
end
