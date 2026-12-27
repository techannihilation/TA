-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name = "CommandInsert",
    desc = "When pressing spacebar and shift, you can insert commands to arbitrary places in queue. When pressing spacebar alone, commands are inserted on front of queue. Based on FrontInsert by jK",
    author = "dizekat",
    date = "Jan,2008",
    license = "GNU GPL, v2 or later",
    layer = 5,
    enabled = true
  }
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

local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")
local GetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local GetUnitPosition = Spring.GetUnitPosition
local sqrt = math.sqrt

local positional = {
  [CMD.MOVE] = true, [CMD.REPAIR] = true, [CMD.RECLAIM] = true,
  [CMD.RESURRECT] = true, [CMD.DGUN] = true, [CMD.GUARD] = true,
  [CMD.FIGHT] = true, [CMD.ATTACK] = true,
}

local function commandPosition(id, x, y, z)
  if not x or (id >= 0 and not positional[id]) then return end
  if z then return x, y, z end
  if x < Game.maxUnits then return GetUnitPosition(x) end
  return Spring.GetFeaturePosition(x - Game.maxUnits)
end

local function distance(dx, dy, dz)
  return sqrt(dx * dx + dy * dy + dz * dz)
end

local function insertPosition(unitID, cx, cy, cz)
  local px, py, pz = GetUnitPosition(unitID)
  if not px then return -1 end
  local prevDist = distance(px - cx, py - cy, pz - cz)
  local shortest, best = math.huge, -1
  -- Read only each command's position. Keep the queue index of non-spatial
  -- commands (WAIT, etc.) even though they add nothing to the path length.
  for i = 1, 100 do
    local id, _, _, x, y, z = GetUnitCurrentCommand(unitID, i)
    if not id then break end
    x, y, z = commandPosition(id, x, y, z)
    if x and x > -1 then
      local nextDist = distance(x - cx, y - cy, z - cz)
      local added = prevDist + nextDist - distance(x - px, y - py, z - pz)
      if added < shortest then
        shortest, best = added, i - 1
      end
      px, py, pz, prevDist = x, y, z, nextDist
    end
  end
  if prevDist < shortest then return -1 end
  return best
end

function widget:CommandNotify(id, params, options)
  local meta = options.meta
  if meta == nil then meta = select(3, Spring.GetModKeyState()) end
  if not meta then return false end
  local opt = 0
  if options.alt then opt = opt + CMD.OPT_ALT end
  if options.ctrl then opt = opt + CMD.OPT_CTRL end
  if options.right then opt = opt + CMD.OPT_RIGHT end
  if not options.shift then
    Spring.GiveOrder(CMD.INSERT, {0, id, opt, unpack(params)}, CMD.OPT_ALT)
    return true
  end

  local cx, cy, cz = commandPosition(id, params[1], params[2], params[3])
  if not cx or cx < -1 then return false end
  local units, groups = Spring.GetSelectedUnits(), {}
  for i = 1, #units do
    local unitID = units[i]
    local pos = insertPosition(unitID, cx, cy, cz)
    local group = groups[pos]
    if not group then
      group = {}
      groups[pos] = group
    end
    group[#group + 1] = unitID
  end
  for pos, group in pairs(groups) do
    if pos == -1 then
      batch.same(group, id, params, CMD.OPT_SHIFT)
    else
      batch.same(group, CMD.INSERT, {pos, id, opt + CMD.OPT_SHIFT, unpack(params)}, CMD.OPT_ALT)
    end
  end
  return true
end
