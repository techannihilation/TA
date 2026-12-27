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
local CMD_PASSIVE = 34571
local passive = {CMD_PASSIVE, {1}, 0}
local maneuver = {CMD.MOVE_STATE, {1}, 0}
local setup = {passive, maneuver}
local halfX, halfZ = Game.mapSizeX / 2, Game.mapSizeZ / 2
local immobile = {}
for defID, ud in pairs(UnitDefs) do
	if ud.isBuilder and not ud.canMove and not ud.isFactory then
		immobile[defID] = true
	end
end

local function available(id)
	return Spring.GetUnitNoSelect(id) == false and Spring.GetUnitIsDead(id) == false
end

local function activate(ids, states)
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
	if #ids == 1 and states then
		local commands = states == setup and {passive, maneuver, orders[1]} or {maneuver, orders[1]}
		Spring.GiveOrderArrayToUnit(ids[1], commands)
		return
	end
	if states then batch.queue(ids, states) end
	batch.paired(ids, orders)
end

local myTeamID
-- A true entry needs setup, false means idle only, nil means not pending.
local pending, pendingIDs = {}, {}
local recovering = false

function widget:PlayerChanged()
	if Spring.GetSpectatingState() then
		WG.immobileBuilderDefs = nil
		myTeamID = nil
		if Spring.GetGameFrame() > 0 then widgetHandler:RemoveWidget(self) end
		return
	end
	myTeamID = Spring.GetMyTeamID()
	WG.immobileBuilderDefs = immobile
end

function widget:Initialize()
	self:PlayerChanged()
	if not myTeamID then return end
	local ids = {}
	for _, id in ipairs(Spring.GetTeamUnits(myTeamID)) do
		if immobile[Spring.GetUnitDefID(id)] and available(id) then
			if WG.catchingUp then
				pendingIDs[#pendingIDs + 1] = id
				pending[id] = false
			else
				ids[#ids + 1] = id
			end
		end
	end
	activate(ids, {maneuver})
end

function widget:Shutdown()
	WG.immobileBuilderDefs = nil
end

function widget:UnitCreated(id, defID, team)
	if team ~= myTeamID or not immobile[defID] then return end
	if pending[id] == nil then pendingIDs[#pendingIDs + 1] = id end
	pending[id] = true
end

widget.UnitGiven = widget.UnitCreated

function widget:UnitIdle(id, defID, team)
	if team ~= myTeamID or not immobile[defID] or pending[id] ~= nil then return end
	pendingIDs[#pendingIDs + 1] = id
	pending[id] = false
end

-- Merge creation and idle events within one simulation frame. A state change
-- can emit UnitIdle just before the engine applies the rest of the queue.
function widget:GameFramePost()
	if #pendingIDs == 0 then return end
	if WG.catchingUp then
		recovering = true
		return
	end

	-- Historical creation events do not imply an empty queue now. Check
	-- current ownership, type (IDs can be reused) and orders in small batches.
	local created, idle = {}, {}
	local last = #pendingIDs
	local first = recovering and math.max(1, last - 63) or 1
	for i = first, last do
		local id = pendingIDs[i]
		if myTeamID and Spring.GetUnitTeam(id) == myTeamID and available(id)
			and (not recovering or (immobile[Spring.GetUnitDefID(id)] and Spring.GetUnitCommandCount(id) == 0)) then
			if pending[id] then
				created[#created + 1] = id
			elseif recovering or Spring.GetUnitCommandCount(id) == 0 then
				idle[#idle + 1] = id
			end
		end
		pending[id], pendingIDs[i] = nil, nil
	end
	recovering = first > 1
	activate(created, setup)
	activate(idle)
end
