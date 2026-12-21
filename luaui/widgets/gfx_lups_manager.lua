-- $Id: gfx_lups_manager.lua 4440 2009-04-19 15:36:53Z licho $
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  author:  jK
--
--  Copyright (C) 2007,2008.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "LupsManager",
    desc      = "",
    author    = "jK",
    date      = "Feb, 2008",
    license   = "GNU GPL, v2 or later",
    layer     = 10,
    enabled   = true,
    handler   = true,
  }
end



--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function MergeTable(table1,table2)
  local result = {}
  for i,v in pairs(table2) do
    if (type(v)=='table') then
      result[i] = MergeTable(v,{})
    else
      result[i] = v
    end
  end
  for i,v in pairs(table1) do
    if (result[i]==nil) then
      if (type(v)=='table') then
        if (type(result[i])~='table') then result[i] = {} end
        result[i] = MergeTable(v,result[i])
      else
        result[i] = v
      end
    end
  end
  return result
end

include("configs/lupsfxs.lua")
include("configs/lupsunitfxs.lua")

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local unitEffects = {}
local function register(definitions)
  for name, effects in pairs(definitions) do
    local def = UnitDefNames[name]
    if def then unitEffects[def.id] = effects end
  end
end

register(effectUnitDefs)
local month = os.date("*t").month
if month == 12 or month == 1 then register(effectUnitDefsXmas) end

local lups, quality
local tracked = {}
local requested, announced, refresh = false, false, false

local function attach(unitID, fx)
  local options = fx.options
  if fx.class == "GroundFlash" then
    options.pos = {Spring.GetUnitPosition(unitID)}
  end
  if options.heightFactor then
    local pos = options.pos or {0, 0, 0}
    options.pos = {pos[1], Spring.GetUnitHeight(unitID) * options.heightFactor, pos[3]}
  end
  if options.radiusFactor then
    options.size = Spring.GetUnitRadius(unitID) * options.radiusFactor
  end
  options.unit = unitID
  local id = lups.AddParticles(fx.class, options)
  options.unit = nil
  if id ~= -1 then return id end
end

-- Keep unchanged emitters alive when the quality changes, including delayed FX.
local function syncEffects(unitID, entry)
  for i, fx in ipairs(entry.effects) do
    local enabled = lups.IsEffectEnabled(fx.class, fx.options)
    if enabled and not entry[i] then
      entry[i] = attach(unitID, fx)
    elseif not enabled and entry[i] then
      lups.RemoveParticles(entry[i])
      entry[i] = nil
    end
  end
end

local function removeUnit(unitID)
  local entry = tracked[unitID]
  if not entry then return end
  for i = 1, #entry.effects do
    if entry[i] then lups.RemoveParticles(entry[i]) end
  end
  tracked[unitID] = nil
end

local function trackUnit(unitID, unitDefID)
  local effects = unitEffects[unitDefID]
  if not effects or tracked[unitID] then return end
  local entry = {effects = effects}
  tracked[unitID] = entry
  syncEffects(unitID, entry)
end

function widget:UnitFinished(unitID, unitDefID)
  if lups then trackUnit(unitID, unitDefID) end
end

function widget:UnitDestroyed(unitID)
  removeUnit(unitID)
end

function widget:UnitEnteredLos(unitID)
  if not lups or tracked[unitID] then return end
  local defID = Spring.GetUnitDefID(unitID)
  if unitEffects[defID] and not Spring.GetUnitIsBeingBuilt(unitID) then
    trackUnit(unitID, defID)
  end
end

function widget:UnitLeftLos(unitID)
  if not tracked[unitID] then return end
  local _, fullView = Spring.GetSpectatingState()
  if not fullView then removeUnit(unitID) end
end

function widget:PlayerChanged(playerID)
  if playerID == Spring.GetMyPlayerID() then refresh = true end
end

function widget:Update()
  if not WG.Lups then
    if not requested then
      requested = true
      widgetHandler:EnableWidget("Lups")
    else
      widgetHandler:RemoveWidget(self)
    end
    return
  end
  if lups ~= WG.Lups then
    lups = WG.Lups
    tracked = {}
    refresh = true
  end

  if not announced and Spring.GetGameFrame() > 0 then
    Spring.SendLuaRulesMsg("lups running")
    announced = true
  end

  local level = lups.GetQuality()
  if refresh then
    refresh = false
    quality = level
    for unitID in pairs(tracked) do removeUnit(unitID) end
    for _, unitID in ipairs(Spring.GetAllUnits()) do
      self:UnitEnteredLos(unitID)
    end
  elseif quality ~= level then
    quality = level
    for unitID, entry in pairs(tracked) do syncEffects(unitID, entry) end
  end
end

function widget:Shutdown()
  if lups == WG.Lups then
    for unitID in pairs(tracked) do removeUnit(unitID) end
  end
  widgetHandler:DisableWidget("Lups")
  if announced then Spring.SendLuaRulesMsg("lups shutdown") end
end
