-- $Id:$
-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------
--
-- Author: jK @2010
-- License: GPLv2 and later
--
-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

local CachedBuildDistance = {}

local function IsFeatureInRange(unitID, featureID, range)
	range = range + 100 -- fudge factor
    local x,y,z = Spring.GetFeaturePosition(featureID)
    local ux,uy,uz = Spring.GetUnitPosition(unitID)
    return ((ux - x)^2 + (uz - z)^2) <= range^2
end

function Spring.Utilities.GetUnitNanoTarget(unitID)
  local buildID = Spring.GetUnitIsBuilding(unitID)
  if buildID then return "building", buildID, false end

  -- Read the first command directly, without allocating a queue and params.
  local cmd, _, _, target, p2, _, _, p5 = Spring.GetUnitCurrentCommand(unitID)
  if not target then return end
  local action, isFeature
  if cmd == CMD.RECLAIM or cmd == CMD.CAPTURE then
    if p2 and not p5 then return end -- area command without a single target
    action = cmd == CMD.RECLAIM and "reclaim" or "capture"
    isFeature = cmd == CMD.RECLAIM and target >= Game.maxUnits
  elseif cmd == CMD.REPAIR then
    action = "repair"
  elseif cmd == CMD.RESURRECT then
    action, isFeature = "resurrect", true
  else
    return
  end

  local defID = Spring.GetUnitDefID(unitID)
  if not defID then return end
  local range = CachedBuildDistance[defID]
  if not range then
    local def = UnitDefs[defID]
    range = def and def.buildDistance or 0
    CachedBuildDistance[defID] = range
  end

  if isFeature then
    target = target - Game.maxUnits
    if Spring.ValidFeatureID(target) and IsFeatureInRange(unitID, target, range) then
      return action, target, true
    end
  elseif Spring.ValidUnitID(target) and Spring.GetUnitSeparation(unitID, target, true) <= range then
    return action, target, false
  end
end
