-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

function gadget:GetInfo()
  return {
    name      = "Tidal Energy Control",
    desc      = "Controls tidal generator energy output",
    author    = "Krogoth86 (modified windmill script by quantum)",
    date      = "March 10, 2008",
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

local tideDefs = {
  [ UnitDefNames['armatidal'].id ] = true,
  [ UnitDefNames['coratidal'].id ] = true,
  [ UnitDefNames['tllatidal'].id ] = true,
  [ UnitDefNames['talon_tide1'].id ] = true,
  [ UnitDefNames['gok_tide1'].id ] = true,
  [ UnitDefNames['rumad_tide1'].id ] = true,
}

-- Unit definitions and map tidal strength are constant throughout the game.
for unitDefID in pairs(tideDefs) do
  local mult = UnitDefs[unitDefID].customParams.energymultiplier or 2
  tideDefs[unitDefID] = Game.tidal * (mult - 1)
end

local tidals = {}
local GetUnitDefID = Spring.GetUnitDefID
local GetUnitIsStunned = Spring.GetUnitIsStunned
local AddUnitResource = Spring.AddUnitResource

function gadget:GameFrame(n)
  if (n+20) % 30 ~= 0 then return end
  for unitID, bonus in pairs(tidals) do
    if not GetUnitIsStunned(unitID) then
      AddUnitResource(unitID, "e", bonus)
    end
  end
end

function gadget:Initialize()
  for _, unitID in ipairs(Spring.GetAllUnits()) do
    local unitDefID = GetUnitDefID(unitID)
    if (tideDefs[unitDefID]) then
      tidals[unitID] = tideDefs[unitDefID]
    end
  end
end


function gadget:UnitFinished(unitID, unitDefID, unitTeam)
  if (tideDefs[unitDefID]) then
    tidals[unitID] = tideDefs[unitDefID]
  end
end


function gadget:UnitTaken(unitID, unitDefID, unitTeam)
  if (tideDefs[unitDefID]) then
    tidals[unitID] = tideDefs[unitDefID]
  end
end


function gadget:UnitDestroyed(unitID, unitDefID, unitTeam)
  if (tideDefs[unitDefID]) then
    tidals[unitID] = nil
  end
end


-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------
