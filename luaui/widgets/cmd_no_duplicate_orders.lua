--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    cmd_no_duplicate_orders.lua
--  brief:   Blocks duplicate Attack and Repair/Build orders
--  author:  Owen Martindell
--
--  Copyright (C) 2008.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "NoDuplicateOrders",
    desc      = "Blocks duplicate Attack and Repair/Build orders 1.1b",
    author    = "TheFatController",
    date      = "16 April, 2008",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")
local GetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local ceil = math.ceil

function widget:PlayerChanged()
  if Spring.GetSpectatingState() then
    widgetHandler:RemoveWidget(self)
  end
end

function widget:Initialize()
  if Spring.IsReplay() or Spring.GetGameFrame() > 0 then
    self:PlayerChanged()
  end
end

function widget:GameStart()
  self:PlayerChanged()
end

local function sameOrder(id, params, buildID, bx, bz, currentID, opts, tag, ...)
  if buildID and currentID == buildID then
    local x, _, z = ...
    return z and ceil(x - 0.5) == bx and ceil(z - 0.5) == bz
  end
  if currentID ~= id or #params ~= select("#", ...) then return false end
  for i = 1, #params do
    if params[i] ~= select(i, ...) then return false end
  end
  return true
end

local function cancelTail(unitID, groups)
  -- Remove only tags seen at click time. Shift-replaying the queue can add
  -- commands again if they finished or were cancelled while the order travelled.
  local count = Spring.GetUnitCommandCount(unitID)
  -- 40 tag floats fit alongside OrderBatch.same's 4000 IDs in an 8192-byte packet.
  for first = 2, count, 40 do
    local tags = {}
    for i = first, math.min(first + 39, count) do
      local _, _, tag = GetUnitCurrentCommand(unitID, i)
      tags[#tags + 1] = tag
    end
    local key = table.concat(tags, ",")
    local group = groups[key]
    if not group then
      group = { tags = tags, units = {} }
      groups[key] = group
    end
    group.units[#group.units + 1] = unitID
  end
end

function widget:CommandNotify(id, params, options)
  if options.coded ~= CMD.OPT_RIGHT or (id ~= CMD.REPAIR and id ~= CMD.ATTACK) then
    return false
  end

  -- Repairing an unfinished building may also mean continuing its build order.
  local buildID, bx, bz
  if id == CMD.REPAIR and #params == 1 and Spring.GetUnitIsBeingBuilt(params[1]) then
    local x, _, z = Spring.GetUnitPosition(params[1])
    local defID = Spring.GetUnitDefID(params[1])
    if x and defID then
      buildID, bx, bz = -defID, ceil(x - 0.5), ceil(z - 0.5)
    end
  end

  local units = Spring.GetSelectedUnits()
  local pending, groups = {}, {}
  for i = 1, #units do
    local unitID = units[i]
    if sameOrder(id, params, buildID, bx, bz, GetUnitCurrentCommand(unitID)) then
      cancelTail(unitID, groups)
    else
      pending[#pending + 1] = unitID
    end
  end
  if #pending == #units then return false end

  if #pending > 0 then batch.same(pending, id, params, options.coded) end
  if not next(groups) then return true end
  local ids, orders = {}, {}
  for _, group in pairs(groups) do
    local unitID = group.units[1]
    -- With a shared command ID and options, even 320 distinct five-tag
    -- removals fit (24 bytes per unit). Only pair controllable, selectable IDs.
    if #group.units == 1 and #group.tags <= 5 and Spring.GetUnitTeam(unitID) == Spring.GetMyTeamID()
        and not Spring.GetUnitNoSelect(unitID) then
      ids[#ids + 1] = unitID
      orders[#orders + 1] = {CMD.REMOVE, group.tags, 0}
    else
      batch.same(group.units, CMD.REMOVE, group.tags, 0)
    end
  end
  if #ids > 0 then batch.paired(ids, orders) end
  return true
end
