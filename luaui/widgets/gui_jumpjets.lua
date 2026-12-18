-- $Id: gui_jumpjets.lua 4207 2009-03-29 01:08:09Z quantum $
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  Copyright (C) 2008.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "Jumjet GUI",
    desc      = "Draws jump arc.",
    author    = "quantum",
    date      = "May 30, 2008",
    license   = "GNU GPL, v2 or later",
    layer     = 10000,
    enabled   = true,
  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local CMD_MOVE, CMD_JUMP, CMD_WANTED_SPEED = CMD.MOVE, 38521, 38825
local glVertex = gl.Vertex
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetActiveCommand = Spring.GetActiveCommand

local jumpDefs = {}
for name, data in pairs(VFS.Include("LuaRules/Configs/jump_defs.lua")) do
  jumpDefs[UnitDefNames[name].id] = data
end

local function GetJumpStart(unitID, shift)
  if shift then
    -- Read only the queue tail. Speed changes have no destination of their own.
    local index = -1
    while true do
      local cmd, _, _, x, y, z = spGetUnitCurrentCommand(unitID, index)
      if not cmd then break end
      if cmd == CMD_MOVE or cmd == CMD_JUMP then return x, y, z end
      if cmd ~= CMD_WANTED_SPEED then return end
      index = index - 1
    end
  end
  return spGetUnitPosition(unitID)
end

local function DrawArc(x, y, z, dx, dy, dz, height, inRange)
  if inRange then
    gl.Color(0.5, 1, 0.5, 1)
  else
    gl.Color(1, 0.5, 0.5, 1)
  end
  for t = 0, 1, 0.01 do
    glVertex(x + dx*t, y + dy*t + (1 - (2*t - 1)^2)*height, z + dz*t)
  end
end

local function DrawMouseArc(unitID, shift, groundPos)
  local jump = jumpDefs[spGetUnitDefID(unitID)]
  if not jump then return end
  local x, y, z = GetJumpStart(unitID, shift)
  if not z then return end

  local dx, dy, dz = groundPos[1] - x, groundPos[2] - y, groundPos[3] - z
  gl.Color(1, 1, 0.5, 1)
  gl.DrawGroundCircle(x, y, z, jump.range, 100)
  local inRange = dx*dx + dz*dz < jump.range*jump.range
  gl.LineStipple('')
  gl.BeginEnd(GL.LINE_STRIP, DrawArc, x, y, z, dx, dy, dz, jump.height, inRange)
  gl.LineStipple(false)
end

function widget:PlayerChanged(playerID)
    if Spring.GetSpectatingState() and Spring.GetGameFrame() > 0 then
        widgetHandler:RemoveWidget(self)
    end
end

function widget:Initialize()
    if Spring.IsReplay() or Spring.GetGameFrame() > 0 then
        widget:PlayerChanged()
    end
end

function widget:GameStart()
  widget:PlayerChanged()
end

function widget:DrawWorld()
  local _, activeCommand = spGetActiveCommand()
  if activeCommand ~= CMD_JUMP then return end
  local mouseX, mouseY = Spring.GetMouseState()
  local category, groundPos = Spring.TraceScreenRay(mouseX, mouseY)
  if category ~= "ground" or not groundPos then return end

  local _, _, _, shift = Spring.GetModKeyState()
  local selected = Spring.GetSelectedUnits()
  for i = 1, #selected do
    DrawMouseArc(selected[i], shift, groundPos)
  end
end
