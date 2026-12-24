--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

if (not gadgetHandler:IsSyncedCode()) then
  return false
end

function gadget:GetInfo()
  return {
    name      = "CobButton",
    desc      = "Shared command buttons for unit script modes",
    author    = "quantum",
    date      = "June 28, 2008",
    license   = "GNU GPL, v2 or later",
    layer     = -10,
    enabled   = true
  }
end

local buttons = VFS.Include("LuaRules/Configs/cob_buttons.lua")
local byID, byDef = {}, {}

-- Each action needs at most two immutable descriptions in Recoil's command cache.
local function description(button, mode)
  return {
    id = button.id,
    name = button.name,
    action = string.lower(button.name),
    type = CMDTYPE.ICON_MODE,
    tooltip = button.tooltip,
    params = {tostring(mode), button.labels[1], button.labels[2]},
  }
end

-- All modes start enabled. The per-unit flag survives LuaRules reloads.
local function currentMode(unitID, button)
  return Spring.GetUnitRulesParam(unitID, button.offParam) == 1 and 0 or 1
end

function gadget:UnitCreated(unitID, unitDefID)
  local button = byDef[unitDefID]
  if button then
    Spring.InsertUnitCmdDesc(unitID, 500, button.modes[currentMode(unitID, button)])
  end
end

function gadget:Initialize()
  for _, button in ipairs(buttons) do
    gadgetHandler:RegisterCMDID(button.id)
    byID[button.id] = button
    button.modes = {[0] = description(button, 0), [1] = description(button, 1)}
    for _, name in ipairs(button.units) do
      byDef[UnitDefNames[name].id] = button
    end
  end
  for _, unitID in ipairs(Spring.GetAllUnits()) do
    self:UnitCreated(unitID, Spring.GetUnitDefID(unitID))
  end
end

function gadget:Shutdown()
  for _, unitID in ipairs(Spring.GetAllUnits()) do
    local button = byDef[Spring.GetUnitDefID(unitID)]
    if button then
      local index = Spring.FindUnitCmdDesc(unitID, button.id)
      if index then Spring.RemoveUnitCmdDesc(unitID, index) end
    end
  end
end

function gadget:AllowCommand(unitID, unitDefID, teamID, cmdID, cmdParams)
  local button = byID[cmdID]
  if not button then return true end

  -- A mixed selection can contain unsupported units and units already in this mode.
  -- Calling a COB toggle twice would reverse the requested change.
  local mode = cmdParams[1]
  if byDef[unitDefID] ~= button or not button.modes[mode] or currentMode(unitID, button) == mode then
    return false
  end

  local index = Spring.FindUnitCmdDesc(unitID, cmdID)
  if not index then return false end

  local cob = button.cob
  if cob == "Shield" and not Spring.GetCOBScriptID(unitID, cob) then
    -- Some generators expose separate commands for each state.
    cob = mode == 1 and "ShieldOn" or "ShieldOff"
  end
  Spring.CallCOBScript(unitID, cob, 0)
  Spring.SetUnitRulesParam(unitID, button.offParam, 1 - mode)
  Spring.EditUnitCmdDesc(unitID, index, button.modes[mode])
  return false
end
