--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  brief:   sets immobile builders to MANEUVERING, and gives them a FIGHT order
--  author:  Dave Rodgers
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
	name		= "ImmobileBuilder",
	desc		= "Sets immobile builders to MANEUVER, with a FIGHT command",
	author		= "trepan",
	date		= "Jan 8, 2007",
	license		= "GNU GPL, v2 or later",
	layer		= 0,
	enabled		= true  --  loaded by default?
  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")
local maneuver = {CMD.MOVE_STATE, {1}, 0}
local setup = {maneuver}
local halfX, halfZ = Game.mapSizeX / 2, Game.mapSizeZ / 2
local immobile = {}
for defID, ud in pairs(UnitDefs) do
	if ud.isBuilder and not ud.canMove and not ud.isFactory and ud.canFight then
		immobile[defID] = true
	end
end

local function activate(ids, setManeuver)
	if #ids == 0 then return end
	local orders = {}
	for i = 1, #ids do
		local x, y, z = Spring.GetUnitPosition(ids[i])
		-- Stay clear of the fight completion radius, pointing inward at map edges.
		x = x + (x > halfX and -50 or 50)
		z = z + (z > halfZ and -50 or 50)
		-- META allows reclaiming enemy units.
		orders[i] = {CMD.FIGHT, {x, y, z}, CMD.OPT_META}
	end
	if #ids == 1 and setManeuver then
		Spring.GiveOrderArrayToUnit(ids[1], {maneuver, orders[1]})
		return
	end
	if setManeuver then batch.queue(ids, setup) end
	batch.paired(ids, orders)
end

local myTeamID
local maxPerFrame = 16
-- FIFO shared by initial setup, team changes and normal idle events.
-- true means setup, false means idle only, nil means not pending.
local pending, queue = {}, {}
local first, last = 1, 0

local function enqueue(id, setupNeeded)
	if pending[id] == nil then
		last = last + 1
		queue[last] = id
	end
	pending[id] = setupNeeded or pending[id] or false
end

function widget:PlayerChanged()
	local team
	if not Spring.GetSpectatingState() then team = Spring.GetMyTeamID() end
	if team == myTeamID then return end
	myTeamID = team
	pending, queue = {}, {}
	first, last = 1, 0
	if not team then return end

	for defID, ids in pairs(Spring.GetTeamUnitsSorted(team)) do
		if immobile[defID] then
			-- Recoil can return sparse unit indices within a definition.
			for _, id in pairs(ids) do enqueue(id, not WG.catchingUp) end
		end
	end
end

widget.Initialize = widget.PlayerChanged
widget.GameStart = widget.PlayerChanged

function widget:UnitFinished(id, defID, team)
	if team == myTeamID and immobile[defID] then enqueue(id, true) end
end

widget.UnitGiven = widget.UnitFinished

function widget:UnitIdle(id, defID, team)
	if team == myTeamID and immobile[defID] then enqueue(id, false) end
end

-- UnitIdle can arrive before the engine applies the rest of a command queue.
-- Recheck every source of work, including initialization and transfers.
function widget:GameFramePost()
	if first > last or WG.catchingUp then return end

	local created, idle = {}, {}
	local stop = math.min(last, first + maxPerFrame - 1)
	for i = first, stop do
		local id = queue[i]
		local setupNeeded = pending[id]
		queue[i], pending[id] = nil, nil
		if Spring.GetUnitTeam(id) == myTeamID and immobile[Spring.GetUnitDefID(id)]
			and Spring.GetUnitIsDead(id) == false and Spring.GetUnitNoSelect(id) == false
			and not Spring.GetUnitIsBeingBuilt(id) and Spring.GetUnitCommandCount(id) == 0 then
			local list = setupNeeded and created or idle
			list[#list + 1] = id
		end
	end
	first = stop + 1
	if first > last then first, last = 1, 0 end
	activate(created, true)
	activate(idle)
end
