--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    gui_build_costs.lua
--  brief:   Shows metal and energy consumption + time required to construct a unit/building.
--  original author:  Milan Satala
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "Build costs 1.02-TechA",
    desc      = "Shows metal and energy consumption + time required to construct a unit/building.",
    author    = "author: BigHead",
    date      = "September 13, 2007",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    handler   = true,
    enabled   = false -- loaded by default?
  }
end

local metalMakersControled = true --change to false if you don't use any metal makers controling widget/ai

local commandsPanelHeight = 0
local width = 245
local height = 55
local windowX=230
local windowY=70
local myTeamID = Spring.GetMyTeamID()
local builders = {}
local debug = false
local commanderBuildSpeed = 100
local fontSize = 12
local commandsPanelWidth = 100
local mouseX, mouseY = 0, 0
local selectedUnits = {}
local selectedBuilders = {}
local selectedBuilderSet = {}
local selectedSpeed, selectedUpkeep, construction
local selectionDirty = false
local resourcesFrame
local resources = {metal = {}, energy = {}}
local metalMakersUpkeep = 0
local tooltipDefaultY = 0
local barWidth = 100
local barHeight = 10
local screenHeight = 0
local screenWidth = 0
local widgetXPosition = 0
local gameSpeed = 1
local spectating = false
local hideBars = false
local willStall = false

local metalMakers = {}
local possibleMetalMakersUpkeep = 0
local possibleMetalMakersProduction = 0
local releasedMetal = 0

local red = {1, 0, 0}
local green = {0, 1, 0}
local white = {1, 1, 1}
local yellow = {1, 1, 0}

local GetGameFrame = Spring.GetGameFrame
local GetUnitDefID = Spring.GetUnitDefID
local GetUnitHealth = Spring.GetUnitHealth
local GetUnitIsBuilding = Spring.GetUnitIsBuilding
local GetUnitResources = Spring.GetUnitResources
local GetTeamUnits = Spring.GetTeamUnits
local GetMouseState = Spring.GetMouseState
local GetSelectedUnits = Spring.GetSelectedUnits
local GetCurrentTooltip = Spring.GetCurrentTooltip
local GetTeamResources = Spring.GetTeamResources
local TraceScreenRay = Spring.TraceScreenRay
local GetUnitTeam = Spring.GetUnitTeam
local AreTeamsAllied = Spring.AreTeamsAllied
local GetGameSpeed = Spring.GetGameSpeed
local GetMyTeamID = Spring.GetMyTeamID
local GetTeamList = Spring.GetTeamList
local GetMyAllyTeamID = Spring.GetMyAllyTeamID

local glColor = gl.Color
local glShape = gl.Shape
local glText = gl.Text
local GL_QUADS = GL.QUADS

local isReplay = Spring.IsReplay()
local GetSpectatingState = Spring.GetSpectatingState

function widget:Initialize()
  widgetXPosition = Spring.GetConfigInt("buildCostsWidgetXPosition", 175) / 1000
  
  spectating =  isSpec() and debug == false
  
  registerUnits()
end

function widget:Shutdown()
  Spring.SetConfigInt("buildCostsWidgetXPosition", widgetXPosition * 1000)
end

function drawFrame(docked)
  if not docked then
    --windowX, windowY = mouseX + 10,mouseY - height/2
  else
    windowX = commandsPanelWidth + 10
    windowY = commandsPanelHeight
  end

  glColor(0.3, 0.3, 0.3, 0.5)
  drawBox(windowX, windowY, width, height)
  glColor(0.0, 0.0, 0.0, 1.0)
end

function drawMediumFrame()
  --windowX, windowY = mouseX + 10,mouseY - height/2
  
  glColor(0.3, 0.3, 0.3, 0.5)
  drawBox(windowX, windowY, width * 0.4, height)
end

function drawBox(x, y, w, h)
  glShape(GL_QUADS, {
    {v = {x, y}},
    {v = {x, y + h}},
    {v = {x + w, y +h}},
    {v = {x + w, y}}
  })
end

function widget:ViewResize(viewSizeX, viewSizeY) 
  screenWidth = viewSizeX
  screenHeight = viewSizeY
  screenStettingChanged()
end

function screenStettingChanged()
  commandsPanelWidth = screenWidth * widgetXPosition
  commandsPanelHeight = screenHeight * 0.125
end


local function invalidateBuilders()
  selectedSpeed, selectedUpkeep, construction = nil, nil, nil
end

function widget:SelectionChanged(units)
  selectedUnits = units
  selectedBuilders, selectedBuilderSet = {}, {}
  for _, unitID in ipairs(units) do
    if builders[unitID] then
      selectedBuilders[#selectedBuilders + 1] = unitID
      selectedBuilderSet[unitID] = true
    end
  end
  selectionDirty = false
  invalidateBuilders()
end

-- A hovered build and its potential assistants share a single builder scan.
local function getConstruction(unitID)
  local frame = GetGameFrame()
  if construction and construction.frame == frame and construction.unitID == unitID then
    return construction
  end
  local info = {frame = frame, unitID = unitID, active = {}, speed = 0,
                metal = 0, energy = 0, allMetal = 0, allEnergy = 0}
  for builderID, builder in pairs(builders) do
    if GetUnitIsBuilding(builderID) == unitID then
      if builderID ~= unitID then
        info.active[builderID] = true
        info.speed = info.speed + builder.originalBuildSpeed
      else
        info.selfSpeed = builder.originalBuildSpeed
      end
      local _, metal, _, energy = GetUnitResources(builderID)
      if metal then
        info.allMetal = info.allMetal + metal
        info.allEnergy = info.allEnergy + energy
        if spectating or builder.owned then
          info.metal = info.metal + metal
          info.energy = info.energy + energy
        end
      end
    end
  end
  construction = info
  return info
end

local function addFactoryBuildingCosts(released)
  local unitID = selectedUnits[1]
  if #selectedUnits ~= 1 or not builders[unitID] or not builders[unitID].unitDef.isFactory then
    return released
  end
  local _, _, _, _, build = GetUnitHealth(unitID)
  if not build or build == 1 then
    return released
  end

  local info = getConstruction(unitID)
  hideBars = true
  return {metal = released.metal + info.allMetal, energy = released.energy + info.allEnergy}
end

function registerUnits()
  builders = {}
  metalMakers = {}
  possibleMetalMakersUpkeep = 0
  possibleMetalMakersProduction = 0
  
  local teams = GetTeamList(GetMyAllyTeamID())
  for _, teamID in ipairs(teams) do
    local units = GetTeamUnits(teamID)
    for _, unitID in ipairs(units) do
      local unitDefID = GetUnitDefID(unitID)
      registerUnit(unitID, unitDefID, teamID)
    end
  end
  resourcesFrame = nil
  widget:SelectionChanged(GetSelectedUnits())
end

function widget:DrawScreen()
  mouseX, mouseY = GetMouseState()
  local _, internalSpeed = GetGameSpeed()
  gameSpeed = internalSpeed
  hideBars = false
  willStall = false

  if selectionDirty then
    self:SelectionChanged(GetSelectedUnits())
  end
  if spectating then
    local newTeamID = GetMyTeamID()
    if newTeamID ~= myTeamID then
      myTeamID = newTeamID
      registerUnits()
    end
    if not assistBuildingTooltip() then
      displayBuildSpeed()
    end
    return
  end

  local tooltip = #selectedBuilders > 0 and GetCurrentTooltip()
  local buildTime, metalCost, energyCost
  if tooltip and tooltip:find("Build:", 1, true) then
    buildTime = tonumber(tooltip:match("Build time (%d+)"))
    metalCost = tonumber(tooltip:match("Metal cost (%d+)"))
    energyCost = tonumber(tooltip:match("Energy cost (%d+)"))
  end
  local speed = buildTime and getSelectedUnitsBuildSpeed()
  if buildTime and buildTime > 0 and metalCost and energyCost and speed > 0 then
    drawFrame(mouseX > commandsPanelWidth)
    local time = buildTime / speed
    local metalConsumption = metalCost / time
    local energyConsumption = energyCost / time
    local releasedExpenditures = addFactoryBuildingCosts(getSelectedUnitsUpkeep())

    drawResourceChange("Energy", "energy", energyConsumption, time, releasedExpenditures.energy, 5, yellow)
    drawResourceChange("Metal", "metal", metalConsumption, time, releasedExpenditures.metal, 20, white)
    drawText("Time: ", 0, 35)    
    
    if not willStall then
      drawText(formatTime(time), 50, 35)
    else
      drawText(formatTime(time) .. " ???", 50, 35)      
    end
    
  elseif not assistBuildingTooltip() then
    displayBuildSpeed()
  end
end

function displayBuildSpeed()
  if #selectedBuilders == 0 then
    return
  end

  local speed = getSelectedUnitsBuildSpeed()
  local str = "Build speed: " .. format(getRelativeBuildSpeed(speed), true)
  
  if # selectedUnits == 1 and builders[selectedUnits[1]] then
    local buildSpeed = builders[selectedUnits[1]].originalBuildSpeed
    if speed > buildSpeed then
      str = str .. " (" .. format(getRelativeBuildSpeed(buildSpeed), true) .. ")"
    end
  end
  if speed > 0 then
    drawFrame(true)
    drawText(str, 0, 35) 
  end
end

function getRelativeBuildSpeed(speed)
  return 100 * speed / commanderBuildSpeed
end

function drawText(str, x, y, op)
  glText(str, windowX + 5 + x, windowY + y, fontSize, op or "o")
end

-- Team income and expense include other sources. Keep the per-unit forecast,
-- but read both resources and maker upkeep together once per simulation frame.
local function readTeamResource(kind)
  local lvl, storage, pull, _, _, _, _, received = GetTeamResources(myTeamID, kind)
  if not lvl then return false end
  local r = resources[kind]
  r.lvl, r.storage, r.pull, r.total, r.exp = lvl, storage, pull, received, 0
  return true
end

local function getMyResources(kind)
  local frame = GetGameFrame()
  if resourcesFrame ~= frame then
    if not readTeamResource("metal") or not readTeamResource("energy") then
      return
    end
    local metal, energy = resources.metal, resources.energy
    metalMakersUpkeep = 0
    for _, unitID in ipairs(GetTeamUnits(myTeamID)) do
      local mm, mu, em, eu = GetUnitResources(unitID)
      if mm then
        metal.total = metal.total + mm - mu
        metal.exp = metal.exp + mu
        energy.total = energy.total + em - eu
        energy.exp = energy.exp + eu
        if metalMakers[unitID] then
          metalMakersUpkeep = metalMakersUpkeep + eu
        end
      end
    end
    resourcesFrame = frame
  end
  local r = resources[kind]
  return r.total, r.lvl, r.storage, r.exp, r.pull > r.exp and r.lvl < r.pull
end

local function applyMetalMakers(type, changeWhenBuilding)
  if metalMakersControled and type == "metal" then  
    changeWhenBuilding = changeWhenBuilding - releasedMetal
  end
  
  releasedMetal = 0
  if metalMakersControled and type == "energy" and possibleMetalMakersUpkeep > 0 then     
    if changeWhenBuilding < 0 then      
      changeWhenBuilding = changeWhenBuilding + metalMakersUpkeep
      
      local releasedEnergy = 0
      if changeWhenBuilding > 0 then
        releasedEnergy = changeWhenBuilding
        changeWhenBuilding = 0                
      else
        releasedEnergy = metalMakersUpkeep
      end
      releasedMetal = possibleMetalMakersProduction * releasedEnergy / possibleMetalMakersUpkeep      
    end
  end

  return changeWhenBuilding
end

function drawResourceChange(name, type, consumption, time, releasedExpenditures, position, color)
  local currentChange, lvl, storage, _, alreadyInStall = getMyResources(type)
  if not currentChange then return end
  local changeWhenBuilding = applyMetalMakers(type, currentChange - consumption + releasedExpenditures)
  drawText(name .. ": ", 0, position)
  drawText(numberToColorText(changeWhenBuilding), 30, position)
  drawText("<-",90, position)
  drawText(numberToColorText(currentChange), 95, position)
  
  if not hideBars then  
    local after = lvl + time * changeWhenBuilding
    drawResourceBar(type, after, lvl, storage, color, changeWhenBuilding, consumption, alreadyInStall, time, position)
  end
end

function drawResourceBar(type, after, lvl, storage, color, changeWhenBuilding, consumption, alreadyInStall, time, position)
    if consumption < 1 or (not alreadyInStall and after > 0) then
      local ratio = barWidth / storage
      glColor(0.2, 0.2, 0.2, 1)
      drawBox(windowX + 135, windowY + position + 3, barWidth, barHeight)
      glColor(color[1], color[2], color[3], 1)
      drawBox(windowX + 135, windowY + position + 3, lvl * ratio, barHeight)      
      if changeWhenBuilding< 0 then
        glColor(1, 0, 0, 1)
        if after < 0 then 
          after = 0
        end
      else
        glColor(0, 1, 0, 1)
        if after > storage then 
          after = storage
        end
      end
      local afterX = after * ratio
      local afetrWidth = (lvl - after) * ratio
      drawBox(windowX + 135 + afterX, windowY + position + 3, afetrWidth, barHeight)
    
    else
      willStall = true
      
      local remainingTime = lvl / (-changeWhenBuilding)
      local str
      if not alreadyInStall and remainingTime > 2 then
        str = "insuff. in " .. format(remainingTime, true) .. "/" .. formatTime(time)
      else
        str = "insuff. " .. type
      end
      glColor(1, 0, 0, 1)
      drawText(str, 130, position, "on")
    end
end

function numberToColorText(n)
  local str = "\255\255\255\255"
  if n < -1 then
    str = "\1\1\255\255 -"
  elseif n > 1 then
    str = "\1\255\1\255 +"
  end
  
  str = str .. string.format("%d", n) .. "\255\255\255\255"
  return str
end

function format(number, noPlus)
  local str = string.format("%d", number)
  if number > 0 and not noPlus then
    str = "+" .. str
  end
  return str
end

function formatTime(time)
  return string.format("%d", 1 + (time / gameSpeed)) .. "s"
end

function getSelectedUnitsUpkeep()
  local frame = GetGameFrame()
  if selectedUpkeep and selectedUpkeep.frame == frame then
    return selectedUpkeep
  end
  local alreadyCounted = {}
  local metal, energy = 0, 0
  for _, unitID in ipairs(selectedBuilders) do
    local metalUse, energyUse = traceUpkeep(unitID, alreadyCounted)
    metal = metal + metalUse
    energy = energy + energyUse
  end
  selectedUpkeep = {frame = frame, metal = metal, energy = energy}
  return selectedUpkeep
end

function traceUpkeep(unitID, alreadyCounted)
  if alreadyCounted[unitID] or not builders[unitID] then
    return 0, 0
  end
  
  local metalMake, metal, energyMake, energy = GetUnitResources(unitID)
  if not metalMake then return 0, 0 end
  for _, guardID in ipairs(builders[unitID].guards) do
    if builders[guardID] and builders[guardID].owned then
      local guarderMetal, guarderEnergy = traceUpkeep(guardID, alreadyCounted)
      metal = metal + guarderMetal
      energy = energy + guarderEnergy
    end
  end
  
  alreadyCounted[unitID] = unitID

  return metal - metalMake + builders[unitID].unitDef.metalMake, energy - energyMake + builders[unitID].unitDef.energyMake
end

-- Count a guard chain once, even when both the builder and its guards
-- are selected. A builder already working on the hovered unit adds no speed.
local function getBuildersBuildSpeed(active)
  local totalSpeed = 0
  for _, unitID in ipairs(selectedBuilders) do
    if not active or not active[unitID] then
      local targetID = builders[unitID].targetID
      while targetID and (not selectedBuilderSet[targetID] or (active and active[targetID])) do
        targetID = builders[targetID].targetID
      end
      if not targetID then
        totalSpeed = totalSpeed + builders[unitID].buildSpeed
      end
    end
  end
  return totalSpeed
end

function getSelectedUnitsBuildSpeed()
  if not selectedSpeed then
    selectedSpeed = getBuildersBuildSpeed()
  end
  return selectedSpeed
end

function widget:CommandNotify(commandID, params, options)
  if selectionDirty then
    self:SelectionChanged(GetSelectedUnits())
  end
  if commandID == 25 then
    local targetID = params[1]
    if not guard(targetID) then
      Spring.Echo("Command canceled - two units can't guard each other")
      return true
    end
  else
    stopGuarding()
  end    
end

function stopGuarding()
  for _, unitID in ipairs(selectedBuilders) do
    changeGuardTarget(unitID, nil)
  end
end

function traceTargets(unitID, testID)
  local targetID = builders[unitID].targetID
  if not targetID then
    return false
  elseif targetID == testID then
    return true
  else
    return traceTargets(targetID, testID)
  end
end

function guard(targetID, units)
  units = units or selectedBuilders
  if not builders[targetID] then
    return true
  end  
  
  for _, unitID in ipairs(units) do
    if builders[unitID] and unitID ~= targetID then
      if traceTargets(targetID, unitID) then
        return false
      end        
      changeGuardTarget(unitID, targetID)
    end
  end
  return true
end

function changeGuardTarget(unitID, targetID)
  local currentTargetID = builders[unitID].targetID
  if currentTargetID == targetID then return end
  invalidateBuilders()

  if currentTargetID then
    local guards = builders[currentTargetID].guards
    for index, guardID in ipairs(guards) do
      if guardID == unitID then
        table.remove(guards, index)
        break
      end
    end 
    changeBuildSpeed(currentTargetID, -builders[unitID].buildSpeed)
  end

  if targetID then
    table.insert(builders[targetID].guards, unitID)
    changeBuildSpeed(targetID, builders[unitID].buildSpeed)
  end
  builders[unitID].targetID = targetID
end

function changeBuildSpeed(unitID, change)
  builders[unitID].buildSpeed = builders[unitID].buildSpeed + change
  local targetID = builders[unitID].targetID 
  if targetID then
    if builders[targetID].targetID ~= unitID then
      changeBuildSpeed(targetID, change)
    end
  end
end

function getTargetsBuild(unitID)
  local targetID = builders[unitID].targetID
  if targetID then
    return getTargetsBuild(targetID)
  else
    return GetUnitIsBuilding(unitID)
  end
end

function constructionTooltip(unitID, originalTarget, build)
  if originalTarget and not builders[originalTarget].unitDef.isFactory then
    return
  end
  local unitDef = UnitDefs[GetUnitDefID(unitID)]
  if not unitDef or not build then return end
  local info = getConstruction(unitID)
  local currentBuildSpeed = info.speed + (info.selfSpeed or 0)
  local metalUpkeep, energyUpkeep = info.metal, info.energy
  local buildLeft = (1 - build) * unitDef.buildTime
  local time =  buildLeft / currentBuildSpeed
  
  local currentTime
  if currentBuildSpeed > 0 then
     currentTime =  formatTime(buildLeft / currentBuildSpeed)
  else
    currentTime = "NEVER"
  end  
  
  if not spectating then
    drawFrame(false)
  else
    drawMediumFrame()
  end
    
  drawConstructionTooltipResource("Energy", "energy", energyUpkeep, time, 5, yellow)
  drawConstructionTooltipResource("Metal", "metal", metalUpkeep, time, 20, white)

  drawText("Time: ", 0, 35) 
  
  if not willStall then
    drawText(currentTime, 50, 35)
  else
    drawText(currentTime .. " ???", 50, 35)
  end
  
  return true
end

function drawConstructionTooltipResource(name, type, consumption, time, position, color)
  drawText(name .. ": ", 0, position)
  drawText(numberToColorText(-consumption), 50, position)
  if spectating then return end

  local currentChange, lvl, storage, exp, alreadyInStall = getMyResources(type)
  if not currentChange then return end
  local changeWhenBuilding = applyMetalMakers(type, currentChange)
  local percent = exp == 0 and 0 or math.min(100, 100 * consumption / exp)
  drawText("(" .. format(percent, true) .. "%)", 80, position)
  
  if not hideBars then
    local after = lvl + time * changeWhenBuilding
    drawResourceBar(type, after, lvl, storage, color, changeWhenBuilding, consumption, alreadyInStall, time, position)
  end   
end

function assistBuildingTooltip()
  local type, data = TraceScreenRay(mouseX, mouseY) 
  
  if type ~= "unit" then
    return
  end
  local unitID = data
  
  local unitTeam = GetUnitTeam(unitID)
  if not unitTeam or not AreTeamsAllied(unitTeam, myTeamID) then
    return
  end
  local health,maxHealth,paralyzeDamage,capture,build = GetUnitHealth(unitID)
  local originalTarget = nil
  
  if not build or build == 1 then
    if builders[unitID] then
      local targetID = getTargetsBuild(unitID)
      if targetID then
        originalTarget = unitID
        unitID = targetID        
        health,maxHealth,paralyzeDamage,capture,build = GetUnitHealth(unitID)
      else        
        return
      end
    else    
      return
    end
  end
  
  if spectating or #selectedBuilders == 0 then
    return constructionTooltip(unitID, originalTarget, build)
  end
  local unitDef = UnitDefs[GetUnitDefID(unitID)]
  if not unitDef or not build then return end
  local info = getConstruction(unitID)
  if not info.extraSpeed then
    info.extraSpeed = getBuildersBuildSpeed(info.active)
  end
  local buildSpeed = info.extraSpeed
  if buildSpeed == 0 then
    return constructionTooltip(unitID, originalTarget, build)
  end

  local currentBuildSpeed = info.speed
  local releasedExpenditures = getSelectedUnitsUpkeep()
  drawFrame(false)

  local buildLeft = (1 - build) * unitDef.buildTime
  local currentTime
  if currentBuildSpeed > 0 then
     currentTime =  formatTime(buildLeft / currentBuildSpeed)
  else
    currentTime = "NEVER"
  end  
  
  local time =  buildLeft / (currentBuildSpeed + buildSpeed)
  local speed = unitDef.buildTime / buildSpeed
  local metal = unitDef.metalCost / speed
  local energy = unitDef.energyCost / speed
  
  drawText("Time: ", 0, 35) 
  drawText(formatTime(time), 50, 35)
  drawText("<-", 78, 35)  
  
  drawResourceChange("Energy", "energy", energy, time, releasedExpenditures.energy, 5, yellow)  
  drawResourceChange("Metal", "metal", metal, time, releasedExpenditures.metal, 20, white)

  if not willStall then
    drawText(currentTime, 95, 35)
  else
    drawText(currentTime .. " ???", 95, 35)
  end
  
  return true
end

function registerUnit(unitID, unitDefID, unitTeam)
  
  if not unitDefID then
    return  
  end   
    
  local unitDef = UnitDefs[unitDefID]
  
  if not unitDef then return end
  if isBuilder(unitDef) then
    if builders[unitID] then return end
    construction = nil
    builders[unitID] = {
      buildSpeed = unitDef.buildSpeed,
      originalBuildSpeed = unitDef.buildSpeed,
      unitDef = unitDef,
      owned = unitTeam == myTeamID,
      guards = {},
    }
    
    if unitDef.customParams.iscommander then
      commanderBuildSpeed = unitDef.buildSpeed
    end
    
  elseif unitTeam == myTeamID and isMetalMaker(unitDef) then    
    registerMetalMaker(unitID, unitDef)
  else
    return
  end
  
  if debug then echo(unitDef.humanName .. " registered") end
end

function registerMetalMaker(unitID, unitDef)
  if metalMakers[unitID] then return end
  metalMakers[unitID] = unitDef
  resourcesFrame = nil
  possibleMetalMakersUpkeep = possibleMetalMakersUpkeep + unitDef.energyUpkeep
  possibleMetalMakersProduction = possibleMetalMakersProduction + unitDef.makesMetal    
end

function unregisterMetalMaker(unitID)
  local unitDef = metalMakers[unitID]
  metalMakers[unitID] = nil
  resourcesFrame = nil
  possibleMetalMakersUpkeep = possibleMetalMakersUpkeep - unitDef.energyUpkeep
  possibleMetalMakersProduction = possibleMetalMakersProduction - unitDef.makesMetal    
end

function isBuilder(unitDef)
  if (unitDef.isBuilder and unitDef.canAssist) or unitDef.isFactory then
    return true
  else
    return false
  end
end

function unregisterUnit(unitID, unitDefID, unitTeam)
  if builders[unitID] then
    changeGuardTarget(unitID, nil)
    -- The whole chain has already been deducted from its parent. Detach
    -- the children directly so a factory with many guards stays linear.
    for _, guardID in ipairs(builders[unitID].guards) do
      local guard = builders[guardID]
      if guard and guard.targetID == unitID then guard.targetID = nil end
    end
    builders[unitID] = nil
    if selectedBuilderSet[unitID] then selectionDirty = true end
    invalidateBuilders()
  elseif metalMakers[unitID] then
    unregisterMetalMaker(unitID)
  else
    return
  end
  if debug then echo(unitID .. " unregistered") end
end

function widget:UnitCreated(unitID, unitDefID, unitTeam)
  if unitTeam == myTeamID then resourcesFrame = nil end
  registerUnit(unitID, unitDefID, unitTeam)
end

function widget:UnitGiven(unitID, unitDefID, unitTeam, oldTeam)
  if unitTeam == myTeamID then
    if builders[unitID] then
      builders[unitID].owned = true
      invalidateBuilders()
    else
      registerUnit(unitID, unitDefID, unitTeam)
      if builders[unitID] then selectionDirty = true end
    end
    resourcesFrame = nil
  end
end

function widget:UnitDestroyed(unitID, unitDefID, unitTeam)
  if unitTeam == myTeamID then resourcesFrame = nil end
  unregisterUnit(unitID, unitDefID, unitTeam)
end

function widget:UnitTaken(unitID, unitDefID, unitTeam, newTeam) 
  if unitTeam == myTeamID then
    resourcesFrame = nil
    if builders[unitID] then
      builders[unitID].owned = false
      if selectedBuilderSet[unitID] then selectionDirty = true end
      invalidateBuilders()
      
    elseif metalMakers[unitID] then
      unregisterMetalMaker(unitID)
    end
  end
end

function widget:UnitFromFactory(unitID, unitDefID, unitTeam, factID, factDefID, userOrders)
  if unitTeam == myTeamID and not userOrders and builders[unitID] and isFactoryGuardWidgetEnabled() then  
    guard(factID, {unitID})
  end
end

function isFactoryGuardWidgetEnabled()
  local factoryGuard = widgetHandler.knownWidgets["FactoryGuard"]
  if not factoryGuard or not factoryGuard.active then
    return false
  else
    return true
  end
end

function isMetalMaker(inUnit)
  if (inUnit.isBuilding) and (inUnit.onOffable) and (inUnit.makesMetal > 0) and (inUnit.energyUpkeep > 0) then
    return true
  else
    return false
  end
end

function widget:TeamDied(teamID)
  if teamID == myTeamID and debug == false then
    spectating = true
    construction = nil
  end
end

function isSpec()
  if isReplay then 
    return true
  end  
  if GetSpectatingState() then 
    return true
  else
    return false
  end
end

function echo(msg)
	if debug then
    Spring.Echo(msg)
   end
end
