
function widget:GetInfo()
	return {
		name      = "Load Own Moving",
		desc      = "Enables loading of your own units when they're moving",
		author    = "Niobium",
		version   = "1.0",
		date      = "June 18, 2010",
		license   = "GNU GPL, v2 or later",
		layer     = 0,
		enabled   = true -- loaded by default?
	}
end

-------------------------------------------------------------------
-- Globals
-------------------------------------------------------------------
local watchList = {}
local isTransport = {} -- isTransport[uDefID] = UnitDefs[uDefID].isTransport

for uDefID, uDef in pairs(UnitDefs) do
	if uDef.isTransport and uDef.canFly then
		isTransport[uDefID] = true
	end
end

-------------------------------------------------------------------
-- Recoil calls UnitCommand before the queue is updated. Read the actual
-- command at the next sample, including loads exposed by a completed order.
-------------------------------------------------------------------
local getCommand = Spring.GetUnitCurrentCommand
local getSeparation = Spring.GetUnitSeparation
local getVelocity = Spring.GetUnitVelocity
local getTeam = Spring.GetUnitTeam
local getNoSelect = Spring.GetUnitNoSelect
local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")

local LOAD = CMD.LOAD_UNITS
local INSERT = CMD.INSERT
local REMOVE = CMD.REMOVE
local myTeam = Spring.GetMyTeamID()
local gameStarted = false

function widget:UnitCommand(id, defID, team)
	if isTransport[defID] and team == myTeam and watchList[id] == nil then
		watchList[id] = false -- sample the next queue before allocating state
	end
end

widget.UnitCmdDone = widget.UnitCommand
widget.UnitGiven = widget.UnitCommand

function widget:UnitDestroyed(id)
	watchList[id] = nil
end

widget.UnitTaken = widget.UnitDestroyed

local function needsRetry(id, state, target, tag, frame)
	local distance = getSeparation(id, target, true)
	if not distance then return false end
	local previous = state.distance
	state.distance = distance
	if target ~= state.target or not previous then
		state.target, state.pending = target, nil
		return false
	end
	-- On the final approach Recoil must refresh the docking point even while
	-- closing the gap. Outside it, leave a successful approach alone.
	if distance >= 100 or (distance > 64 and distance < previous) then return false end
	if tag == state.pending and frame < state.retryFrame then return false end

	local vx, _, vz = getVelocity(target)
	return vx and (vx ~= 0 or vz ~= 0) and getNoSelect(id) == false
end

function widget:GameFrame(frame)
	if frame % 10 ~= 0 or WG.catchingUp then return end
	local ids, orders
	for id, state in pairs(watchList) do
		local cmd, options, tag, target, extra = getCommand(id)
		if cmd ~= LOAD or not target or extra or getTeam(target) ~= myTeam then
			watchList[id] = nil
		elseif not state then
			watchList[id] = {target = target, distance = getSeparation(id, target, true)}
		elseif needsRetry(id, state, target, tag, frame) then
			-- Replace just the stalled load. Addressing the insertion by tag
			-- also makes a late retry harmless if the player canceled the load.
			if not ids then ids, orders = {}, {} end
			ids[#ids + 1] = id
			orders[#orders + 1] = {INSERT, {tag, LOAD, options, target}, 0}
			ids[#ids + 1] = id
			orders[#orders + 1] = {REMOVE, {tag}, 0}
			state.pending, state.retryFrame = tag, frame + 30
		end
	end
	if ids then batch.paired(ids, orders) end
end

function widget:PlayerChanged()
	if Spring.IsReplay() or (Spring.GetSpectatingState() and (Spring.GetGameFrame() > 0 or gameStarted)) then
		widgetHandler:RemoveWidget(self)
		return
	end
	local team = Spring.GetMyTeamID()
	if team ~= myTeam then
		myTeam, watchList = team, {}
	end
end

function widget:GameStart()
	gameStarted = true
	self:PlayerChanged()
end

widget.Initialize = widget.PlayerChanged
