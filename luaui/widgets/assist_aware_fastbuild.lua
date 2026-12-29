function widget:GetInfo()
  return {
    name      = "Assist-Aware FastBuild",
    desc      = "Safely skips construction tasks only when other builders can finish and redirects builders based on metal/energy needs",
    author    = "[ur]uncle", -- inspired by build queue fast forward by his_face, widget re-written from scratch
    date      = "2025-11-23",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true,
  }
end

--------------------------------------------------------------------------------
-- Local references
--------------------------------------------------------------------------------

local spGetMyTeamID         = Spring.GetMyTeamID
local spGetGameFrame        = Spring.GetGameFrame
local spGetSpectatingState  = Spring.GetSpectatingState
local spIsReplay            = Spring.IsReplay
local spGetTeamUnits        = Spring.GetTeamUnits
local spGetUnitDefID        = Spring.GetUnitDefID
local spGetUnitIsBuilding   = Spring.GetUnitIsBuilding
local spGetUnitHealth       = Spring.GetUnitHealth
local spGetUnitCommands     = Spring.GetUnitCommands
local spGiveOrderToUnit     = Spring.GiveOrderToUnit
local spGiveOrderArrayToUnit = Spring.GiveOrderArrayToUnit
local spGetTeamResources    = Spring.GetTeamResources
local spGetUnitResources    = Spring.GetUnitResources
local spGetUnitPosition     = Spring.GetUnitPosition
local spGetUnitsInCylinder  = Spring.GetUnitsInCylinder
local spGetSelectedUnitsSorted = Spring.GetSelectedUnitsSorted

local CMD_MOVE   = CMD.MOVE
local CMD_REPAIR = CMD.REPAIR
local CMD_REMOVE = CMD.REMOVE
local CMD_INSERT = CMD.INSERT

--------------------------------------------------------------------------------
-- Config
--------------------------------------------------------------------------------

local mainIterationModuloLimit = 5
local MAX_CMDS                = 32
local RESOURCE_HISTORY_LENGTH = 7
local SKIP_PERCENTAGE = 0.01 -- 1%

-- Nano turrets can be construction targets, but FastBuild never counts or orders them.
local nanoDefs = {}
for name in pairs(VFS.Include("gamedata/alldefs_config.lua")) do
  local ud = UnitDefNames[name]
  if ud then nanoDefs[ud.id] = true end
end
--------------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------------

local myTeamID = spGetMyTeamID()

local builders = {}
local activeBuilders, targets = {}, {}
-- Only one builder may leave each target before it finishes.
local departedBuilder = {}

-- Resource trend history
local metalTrendHistory  = {}
local energyTrendHistory = {}
local historyIndex       = 0
local historyCount       = 0

-- Last resource snapshot
local lastMetal, lastMetalStorage, lastMetalNet = 0, 0, 0
local lastEnergy, lastEnergyStorage, lastEnergyNet = 0, 0, 0

--------------------------------------------------------------------------------
-- Utility / classification
--------------------------------------------------------------------------------

local function isMobileConstructor(ud)
  return ud and ud.isBuilder and ud.canMove and not ud.isFactory
end

local function isBuilderUnitDef(ud)
  if not ud then
    return false
  end
  -- Generic builder / factory detection
  if ud.isFactory or ud.isBuilder then
    return true
  end
  if ud.canAssist or ud.canReclaim or ud.canRepair then
    return true
  end
  return false
end

local function registerBuilder(unitID, unitDefID, unitTeam)
  if unitTeam ~= myTeamID then
    return
  end
  if not unitDefID then
    unitDefID = spGetUnitDefID(unitID)
  end
  if nanoDefs[unitDefID] then return end
  local ud = unitDefID and UnitDefs[unitDefID]
  if not isBuilderUnitDef(ud) then
    return
  end

  builders[unitID] = {
    id = unitID,
    buildSpeed = ud.buildSpeed or 0,
    buildDistance = ud.buildDistance or 200,
    mobile = isMobileConstructor(ud),
  }
end

local function clearTarget(unitID)
  targets[unitID] = nil
  local builder = builders[departedBuilder[unitID]]
  if builder and builder.previousBuilding == unitID then
    builder.previousBuilding = nil
  end
  departedBuilder[unitID] = nil
end

local function registerUnits()
  local teamUnits = spGetTeamUnits(myTeamID)
  if not teamUnits then
    return
  end
  for i = 1, #teamUnits do
    registerBuilder(teamUnits[i], nil, myTeamID)
  end
end

local function isUnitFinished(unitID)
  if not unitID then
    return true
  end
  local _, _, _, _, buildProgress = spGetUnitHealth(unitID)
  if not buildProgress then
    -- Probably destroyed or out of LOS; treat as finished
    return true
  end
  return buildProgress >= 1
end

--------------------------------------------------------------------------------
-- Resource trend and estimates
--------------------------------------------------------------------------------

local function updateResourceTrends()
  local curM, storM, _, incM, expM = spGetTeamResources(myTeamID, "metal")
  local curE, storE, _, incE, expE = spGetTeamResources(myTeamID, "energy")

  if not curM or not curE then
    return
  end

  local netM = (incM or 0) - (expM or 0)
  local netE = (incE or 0) - (expE or 0)

  lastMetal, lastMetalStorage, lastMetalNet     = curM, storM or 0, netM
  lastEnergy, lastEnergyStorage, lastEnergyNet  = curE, storE or 0, netE

  historyIndex = (historyIndex % RESOURCE_HISTORY_LENGTH) + 1
  historyCount = math.min(historyCount + 1, RESOURCE_HISTORY_LENGTH)

  metalTrendHistory[historyIndex]  = netM
  energyTrendHistory[historyIndex] = netE
  return true
end

local function getTrendPositive(history)
  if historyCount == 0 then
    return true -- neutral default
  end
  local pos, neg = 0, 0
  for i = 1, historyCount do
    local v = history[i] or 0
    if v > 0.1 then
      pos = pos + 1
    elseif v < -0.1 then
      neg = neg + 1
    end
  end
  return pos >= neg
end

local metalTrendOK, energyTrendOK

local function isMetalStalling()
  if lastMetalStorage <= 0 then
    return false
  end
  if lastMetal < lastMetalStorage * 0.1 and lastMetalNet < 0 then
    return true
  end
  return false
end

local function isEnergyStalling()
  if lastEnergyStorage <= 0 then
    return false
  end
  if lastEnergy < lastEnergyStorage * 0.1 and lastEnergyNet < 0 then
    return true
  end
  return false
end

-- Read the selection at most once per iteration, only under resource pressure.
local selectedMetalUse, selectedEnergyUse
local function sampleSelection()
  -- Exclude entire nano groups from both the resource sample and its divisor.
  local totalMU, totalEU, count = 0, 0, 0
  for defID, units in pairs(spGetSelectedUnitsSorted()) do
    if not nanoDefs[defID] then
      for i = 1, #units do
        local _, smu, _, seu = spGetUnitResources(units[i])
        if smu or seu then
          totalMU = totalMU + (smu or 0)
          totalEU = totalEU + (seu or 0)
          count   = count + 1
        end
      end
    end
  end
  selectedMetalUse = count > 0 and totalMU / count or 0
  selectedEnergyUse = count > 0 and totalEU / count or 0
end

--------------------------------------------------------------------------------
-- Time / resource decision helpers
--------------------------------------------------------------------------------

local function computeSecondsLeft(targetID, targetDef, totalBuildSpeed)
  if not targetID or not targetDef or not totalBuildSpeed or totalBuildSpeed <= 0 then
    return nil
  end
  local _, _, _, _, buildProgress = spGetUnitHealth(targetID)
  if not buildProgress or buildProgress >= 1 or buildProgress < SKIP_PERCENTAGE then
    return nil
  end

  local remainingProgress = 1 - buildProgress
  local B = targetDef.buildTime or 1
  -- framesLeft = remainingProgress * B / totalBuildSpeed
  local framesLeft  = remainingProgress * B / totalBuildSpeed
  local secondsLeft = framesLeft / 30
  return secondsLeft
end


local function isTimeToMoveOn(secondsLeft, builderState, totalBuildSpeed)
  if not secondsLeft or not totalBuildSpeed or totalBuildSpeed <= 0 then
    return false
  end

  -- Very long remaining time: do not move on
  if secondsLeft > 20 then
    return false
  end

  local builderShare = 0
  if builderState and builderState.buildSpeed and builderState.buildSpeed > 0 then
    builderShare = builderState.buildSpeed / totalBuildSpeed
  end

  -- If it is almost finished, always OK to move on
  if secondsLeft < 1 then
    return true
  end

  -- Moderate time, small share: OK
  if builderShare < 0.25 and secondsLeft < 8 then
    return true
  end

  -- Shorter time, moderate share: OK
  if builderShare < 0.5 and secondsLeft < 4 then
    return true
  end

  return false
end

local function isResourceToMoveOn(secondsLeft, builderID)
  local curM, storM, netM = lastMetal, lastMetalStorage, lastMetalNet
  local curE, storE, netE = lastEnergy, lastEnergyStorage, lastEnergyNet

  -- Hard safety: already extremely low and draining, avoid changes
  if storM and storM > 0 and curM < storM * 0.05 and netM < 0 then
    return false
  end
  if storE and storE > 0 and curE < storE * 0.05 and netE < 0 then
    return false
  end

  if metalTrendOK and energyTrendOK then return true end

  -- GetUnitResources returns metal make/use, then energy make/use.
  if not selectedMetalUse then sampleSelection() end
  local _, metalUse, _, energyUse = spGetUnitResources(builderID)
  local projectedM = curM + (netM + (metalUse or 0) + selectedMetalUse) * secondsLeft
  local projectedE = curE + (netE + (energyUse or 0) + selectedEnergyUse) * secondsLeft

  if projectedM < 0 or projectedE < 0 then
    return false
  end

  if storM and storM > 0 and projectedM > storM * 1.5 then
    return false
  end
  if storE and storE > 0 and projectedE > storE * 1.5 then
    return false
  end

  return true
end

--------------------------------------------------------------------------------
-- Queue scanning
--------------------------------------------------------------------------------

-- Returns: cmdQueue, curIndex, nextIndex
local function scanBuildQueue(builderID, targetDefID)
  local cmdQueue = spGetUnitCommands(builderID, MAX_CMDS)
  if not cmdQueue or #cmdQueue == 0 or not targetDefID then
    return nil, nil, nil
  end

  local curIndex, nextIndex
  for i = 1, #cmdQueue do
    local cmd = cmdQueue[i]
    local id  = cmd.id
    if id and id < 0 then
      local buildDefID = -id
      if not curIndex and buildDefID == targetDefID then
        curIndex = i
      elseif curIndex and not nextIndex then
        nextIndex = i
        break
      end
    end
  end

  return cmdQueue, curIndex, nextIndex
end

local function buildTagsToRemove(cmdQueue, curIndex)
  if not cmdQueue or not curIndex then
    return nil
  end

  local tagsToRemove = {}
  local curCmd = cmdQueue[curIndex]
  if not curCmd or not curCmd.tag then
    return nil
  end
  tagsToRemove[#tagsToRemove + 1] = curCmd.tag

  -- Optionally remove preceding MOVE command
  if curIndex > 1 then
    local prevCmd = cmdQueue[curIndex - 1]
    if prevCmd and prevCmd.id == CMD_MOVE and prevCmd.tag then
      tagsToRemove[#tagsToRemove + 1] = prevCmd.tag
    end
  end

  if #tagsToRemove == 0 then
    return nil
  end

  return tagsToRemove
end

--------------------------------------------------------------------------------
-- Resource property analysis for MM / energy logic
--------------------------------------------------------------------------------

local makerDefs = VFS.Include("LuaRules/Configs/maker_defs.lua")
local resourceProperties = {}

local function getResourceProperties(unitDefID, unitDef)
  if resourceProperties[unitDefID] then return resourceProperties[unitDefID] end
  if not unitDef and unitDefID then
    unitDef = UnitDefs[unitDefID]
  end
  if not unitDef then
    return nil
  end

  local cp = unitDef.customParams or {}

  local metalMake    = unitDef.metalMake or tonumber(cp.metal_make) or 0
  local energyMake   = unitDef.energyMake or tonumber(cp.energy_make) or 0
  local energyUpkeep = unitDef.energyUpkeep or tonumber(cp.energy_upkeep) or 0
  local extractsMetal = unitDef.extractsMetal or tonumber(cp.extracts_metal) or 0

  local tidalGenerator = unitDef.tidalGenerator or tonumber(cp.tidal_generator) or 0
  local windGenerator  = unitDef.windGenerator  or tonumber(cp.wind_generator)  or 0

  local avgWind = 0
  if windGenerator and windGenerator > 0 and Game.windMin and Game.windMax then
    local avgWindSpeed = (Game.windMin + Game.windMax) * 0.5
    avgWind = windGenerator * avgWindSpeed
  end

  local tidal = 0
  if tidalGenerator and tidalGenerator > 0 and Game.tidal then
    tidal = tidalGenerator * Game.tidal
  end

  local energyPerSecond = energyMake + avgWind + tidal - (energyUpkeep or 0)
  local metalPerSecond  = metalMake + extractsMetal

  -- Metal maker detection
  local isMetalMaker = false
  if metalMake > 0 and (energyUpkeep or 0) > 0 then
    isMetalMaker = true
  end
  if cp.metal_maker == "1" or cp.metalMaker == "1" then
    isMetalMaker = true
  end
  -- TechA's conversion gadget supplies the capacity and efficiency, not
  -- UnitDef.metalMake. Rank makers by the same full-output rate as the gadget.
  local maker = makerDefs[unitDefID]
  if maker then
    metalPerSecond = maker.c * maker.e
    isMetalMaker = true
  end

  local isEnergyProducer = (energyPerSecond or 0) > 0

  resourceProperties[unitDefID] = {
    metalPerSecond   = metalPerSecond,
    energyPerSecond  = energyPerSecond,
    isMetalMaker     = isMetalMaker,
    isEnergyProducer = isEnergyProducer,
  }
  return resourceProperties[unitDefID]
end

--------------------------------------------------------------------------------
-- MM / energy assist redirection
--------------------------------------------------------------------------------

local function redirectBuilderToAssist(builderID, builderState, currentTargetID, targetDefID, assistTargetID)
  -- Only replace the active build. When assisting via REPAIR or GUARD, a
  -- queued build of the same type may belong to a different construction site.
  local queue = spGetUnitCommands(builderID, 2)
  local current = queue and queue[1]
  if not current then return end
  if current.id == CMD_REPAIR and current.params[1] ~= currentTargetID then return end
  local index = current.id == CMD_MOVE and 2 or 1
  local tags = queue[index] and queue[index].id == -targetDefID and buildTagsToRemove(queue, index)
  if not tags and (current.id == CMD_MOVE or current.id < 0 or current.id == CMD.WAIT) then return end
  -- ALT addresses queue position zero. Without it Recoil looks for tag zero.
  local params = {0, CMD_REPAIR, 0, assistTargetID}
  local sent
  if tags then
    sent = spGiveOrderArrayToUnit(builderID, {
      {CMD_REMOVE, tags, CMD.OPT_CTRL},
      {CMD_INSERT, params, CMD.OPT_ALT},
    })
  else
    sent = spGiveOrderToUnit(builderID, CMD_INSERT, params, CMD.OPT_ALT)
  end
  if sent then
    builderState.previousBuilding = currentTargetID
    departedBuilder[currentTargetID] = builderID
  end
end

local function runAssistLogic(builderID, builderState, targetID, targetDefID, targetDef)
  if not builderID or not builderState or not targetID or not targetDefID or not targetDef then
    return
  end

  local resProps = getResourceProperties(targetDefID, targetDef)
  if not resProps or (not resProps.isMetalMaker and not resProps.isEnergyProducer) then
    return
  end

  local energyStall = isEnergyStalling()
  local needsEnergy = resProps.isMetalMaker and energyStall
  local needsMaker = resProps.isEnergyProducer and not resProps.isMetalMaker and not energyStall and isMetalStalling()
  local needsUpgrade = resProps.isMetalMaker and energyTrendOK and not metalTrendOK
  if not (needsEnergy or needsMaker or needsUpgrade) then return end

  local x, _, z = spGetUnitPosition(builderID, true)
  if not x or not z then
    return
  end

  local radius = builderState.buildDistance
  local neighbors = spGetUnitsInCylinder(x, z, radius, myTeamID)
  if not neighbors or #neighbors == 0 then
    return
  end

  local bestEnergyID, bestEnergyScore = nil, -1
  local bestMMID, bestMMScore = nil, -1

  for i = 1, #neighbors do
    local nid = neighbors[i]
    if nid ~= targetID then
      local nDefID = spGetUnitDefID(nid)
      local nDef   = nDefID and UnitDefs[nDefID]
      if nDef then
        local _, _, _, _, buildProgress = spGetUnitHealth(nid)
        if buildProgress and buildProgress < 1 then
          local nRes = getResourceProperties(nDefID, nDef)
          if nRes then
            if nRes.isEnergyProducer and nRes.energyPerSecond > bestEnergyScore then
              bestEnergyScore = nRes.energyPerSecond
              bestEnergyID    = nid
            end
            if nRes.isMetalMaker and nRes.metalPerSecond > bestMMScore then
              bestMMScore = nRes.metalPerSecond
              bestMMID    = nid
            end
          end
        end
      end
    end
  end

  local assistTargetID = nil

  -- If building metal maker but energy is stalling, prioritize nearby energy producer
  if needsEnergy and bestEnergyID then
    assistTargetID = bestEnergyID
  end

  -- If building non-maker energy, metal is stalling and energy trend is OK, assist better metal maker
  if not assistTargetID and needsMaker and bestMMID then
    assistTargetID = bestMMID
  end

  -- If already building a weak metal maker and energy is plentiful, redirect to a stronger one
  if not assistTargetID and needsUpgrade and bestMMID and bestMMScore > resProps.metalPerSecond * 1.2 then
    assistTargetID = bestMMID
  end

  if assistTargetID then
    redirectBuilderToAssist(builderID, builderState, targetID, targetDefID, assistTargetID)
  end
end

--------------------------------------------------------------------------------
-- Fast-forward core logic
--------------------------------------------------------------------------------

local function maybeFastForwardBuilder(builderID, builderState, targetID, targetDefID, targetDef, totalBuildSpeed, secondsLeft)
  if not builderID or not builderState or not targetID or not targetDefID or not targetDef then
    return
  end

  -- Do not try to fast-forward the same building repeatedly
  if departedBuilder[targetID] then
    return
  end

  -- Respect previousBuilding flag: wait until previous building is done/gone
  if builderState.previousBuilding then
    if isUnitFinished(builderState.previousBuilding) then
      builderState.previousBuilding = nil
    else
      return
    end
  end

  if not isTimeToMoveOn(secondsLeft, builderState, totalBuildSpeed) then
    return
  end
  if not isResourceToMoveOn(secondsLeft, builderID) then
    return
  end

  local cmdQueue, curIndex, nextIndex = scanBuildQueue(builderID, targetDefID)
  if not cmdQueue or not curIndex or not nextIndex then
    -- Must have both current and at least one later build command
    return
  end

  local tagsToRemove = buildTagsToRemove(cmdQueue, curIndex)
  if not tagsToRemove or #tagsToRemove == 0 then
    return
  end

  spGiveOrderToUnit(builderID, CMD_REMOVE, tagsToRemove, {"ctrl"})

  builderState.previousBuilding = targetID
  departedBuilder[targetID] = builderID
end

--------------------------------------------------------------------------------
-- Per-frame iteration
--------------------------------------------------------------------------------

local function builderIteration(frame)
  if not updateResourceTrends() or WG.catchingUp then return end

  -- Preserve builder order, but visit only active builders in the decision pass.
  local count = 0
  for id, builder in pairs(builders) do
    local targetID = spGetUnitIsBuilding(id)
    if targetID and not departedBuilder[targetID] then
      count = count + 1
      activeBuilders[count] = builder
      local target = targets[targetID]
      if not target then
        target = {id = targetID}
        targets[targetID] = target
      end
      if target.frame ~= frame then
        target.frame, target.count, target.speed = frame, 0, 0
        target.defID, target.secondsLeft = nil, nil
      end
      target.count = target.count + 1
      target.speed = target.speed + builder.buildSpeed
      builder.target = target
    end
  end

  if count == 0 then return end
  metalTrendOK = getTrendPositive(metalTrendHistory)
  energyTrendOK = getTrendPositive(energyTrendHistory)
  selectedMetalUse, selectedEnergyUse = nil, nil

  for i = 1, count do
    local builder = activeBuilders[i]
    local target = builder.target
    activeBuilders[i], builder.target = nil, nil
    -- Nano turrets are excluded at registration. A mobile constructor
    -- may leave only if another registered builder is working here.
    if (target.count > 1 or not builder.mobile) and target.speed > 0 and not departedBuilder[target.id] then
      if not target.defID then
        target.defID = spGetUnitDefID(target.id)
        target.secondsLeft = computeSecondsLeft(target.id, UnitDefs[target.defID], target.speed)
      end
      local def = UnitDefs[target.defID]
      if def then
        runAssistLogic(builder.id, builder, target.id, target.defID, def)
        if target.secondsLeft and target.secondsLeft > 0 then
          maybeFastForwardBuilder(builder.id, builder, target.id, target.defID, def, target.speed, target.secondsLeft)
        end
      end
    end
  end
end

--------------------------------------------------------------------------------
-- Widget lifecycle
--------------------------------------------------------------------------------

function widget:Initialize()
  myTeamID = spGetMyTeamID()
  if spGetSpectatingState() or spIsReplay() then
    self:PlayerChanged()
  end
  registerUnits()
end

function widget:GameStart()
  self:PlayerChanged()
end

function widget:PlayerChanged(playerID)
  myTeamID = spGetMyTeamID()
  local spectating = spGetSpectatingState()
  if spectating and spGetGameFrame() > 0 then
    widgetHandler:RemoveWidget(self)
  end
end

function widget:GameFrame(n)
  if n % mainIterationModuloLimit == 0 then
    builderIteration(n)
  end
end

--------------------------------------------------------------------------------
-- Unit call-ins
--------------------------------------------------------------------------------

function widget:UnitCreated(unitID, unitDefID, unitTeam)
  if unitTeam == myTeamID then
    registerBuilder(unitID, unitDefID, unitTeam)
  end
end

function widget:UnitGiven(unitID, unitDefID, newTeam, oldTeam)
  if newTeam == myTeamID then
    registerBuilder(unitID, unitDefID, newTeam)
  elseif oldTeam == myTeamID then
    builders[unitID] = nil
  end
end

function widget:UnitFinished(unitID, unitDefID, unitTeam)
  clearTarget(unitID)
end

function widget:UnitDestroyed(unitID, unitDefID, unitTeam)
  builders[unitID] = nil
  clearTarget(unitID)
end
