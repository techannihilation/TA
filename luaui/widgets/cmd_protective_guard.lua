function widget:GetInfo()
	return {
		name	= "Protective Guard",
		desc	= "guards rather than follows vulnerable units",
		author  = "zoggop",
		date 	= "February 2014",
		license	= "whatever",
		layer 	= 0,
		enabled	= false
	}
end

local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")
local CMD_FORCE_MOVE = VFS.Include("LuaRules/Configs/customcmds.lua", nil, VFS.GAME).FORCE_MOVE
local GetUnitPosition = Spring.GetUnitPosition
local GetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local abs, atan2, cos, sin = math.abs, math.atan2, math.cos, math.sin
local max, min, ceil = math.max, math.min, math.ceil
local circle = math.pi * 2
local maxX, maxZ = Game.mapSizeX - 32, Game.mapSizeZ - 32
local guards, targets, stateChanges = {}, {}, {}

local interruptCmd = {
	[CMD.STOP] = true, [CMD.MOVE] = true, [CMD_FORCE_MOVE] = true,
	[CMD.PATROL] = true, [CMD.FIGHT] = true, [CMD.ATTACK] = true,
	[CMD.AREA_ATTACK] = true, [CMD.GUARD] = true, [CMD.REPAIR] = true,
	[CMD.RECLAIM] = true, [CMD.RESURRECT] = true, [CMD.CAPTURE] = true,
	[CMD.WAIT] = true, [CMD.INSERT] = true, [CMD.REMOVE] = true, [140] = true,
}

local function unitSize(def)
	return ceil(8 * math.sqrt(def.xsize * def.xsize + def.zsize * def.zsize))
end

local function constrain(x, z)
	return max(32, min(maxX, x)), max(32, min(maxZ, z))
end

local function distanceSq(x, z, tx, tz)
	local dx, dz = x - tx, z - tz
	return dx * dx + dz * dz
end

local function setMoveState(guard, state)
	if guard.state == state then return end
	guard.state = state
	stateChanges[guard.id] = state
end

local function flushStates()
	local groups = {}
	for id, state in pairs(stateChanges) do
		local group = groups[state]
		if not group then
			group = {}
			groups[state] = group
		end
		group[#group + 1] = id
		stateChanges[id] = nil
	end
	for state, group in pairs(groups) do
		batch.same(group, CMD.MOVE_STATE, {state}, 0)
	end
end

local function removeGuard(guard, lost)
	local target = guard.target
	target.guards[guard.id] = nil
	guards[guard.id] = nil
	if guard.angle then target.reslot = true end
	if not next(target.guards) then targets[target.id] = nil end
	if not lost and not WG.catchingUp then setMoveState(guard, guard.initialState) end
end

local function assignGuard(id, defID, targetID, initialState)
	local def = UnitDefs[defID]
	if not (def.canMove and def.canAttack) or def.canAssist or def.canRepair or def.canFly then return end
	local targetDef = UnitDefs[Spring.GetUnitDefID(targetID)]
	if not targetDef or def.speed <= targetDef.speed or not Spring.IsUnitAllied(targetID) then return end
	local target = targets[targetID]
	if not target then
		local radius = unitSize(targetDef) / 2
		target = {
			id = targetID, guards = {}, radius = radius, distance = radius + 100,
			mobile = targetDef.canMove, angle = math.random() * circle,
		}
		targets[targetID] = target
	end
	local _, state = Spring.GetUnitStates(id, false)
	local guard = {
		id = id, target = target, initialState = initialState or state, state = state,
		size = unitSize(def), combatRadius = def.maxWeaponRange + def.speed,
	}
	target.guards[id], guards[id] = guard, guard
end

function widget:PlayerChanged()
	if Spring.GetSpectatingState() and Spring.GetGameFrame() > 0 then
		widgetHandler:RemoveWidget(self)
	end
end

function widget:Initialize()
	self:PlayerChanged()
end

function widget:GameStart()
	self:PlayerChanged()
end

-- Stop issuing formation moves as soon as the player clicks. UnitCommand
-- can arrive after the next formation tick, especially on high latency links.
function widget:UnitCommandNotify(id, cmd)
	local guard = guards[id]
	if guard and interruptCmd[cmd] then guard.holdUntil = Spring.GetGameFrame() + 150 end
end

function widget:CommandNotify(cmd)
	if next(guards) and interruptCmd[cmd] then
		local units = Spring.GetSelectedUnits()
		for i = 1, #units do self:UnitCommandNotify(units[i], cmd) end
	end
	return false
end

function widget:UnitCommand(id, defID, team, cmd, params, opts, tag, playerID)
	if not interruptCmd[cmd] or opts.internal or team ~= Spring.GetMyTeamID() then return end
	local guard = guards[id]
	local own = playerID == Spring.GetMyPlayerID()
	if guard then
		-- Match just the pending network echo for this guard, not other players'
		-- commands. Positions in the packet are single-precision floats.
		if own and guard.pending == cmd and opts.coded == 0 then
			if (cmd == CMD.MOVE and abs(params[1] - guard.mx) < 0.02 and abs(params[3] - guard.mz) < 0.02)
					or (cmd == CMD.GUARD and params[1] == guard.target.id) then
				guard.pending = nil
				return
			end
		end
		removeGuard(guard)
	end
	-- Never replace a manually queued route or automate a teammate's orders.
	if cmd == CMD.GUARD and not opts.shift and not WG.catchingUp and (own or playerID == -1) then
		assignGuard(id, defID, params[1], guard and guard.initialState)
	end
end

function widget:UnitDestroyed(id)
	if guards[id] then removeGuard(guards[id], true) end
	stateChanges[id] = nil
	local target = targets[id]
	if target then
		for _, guard in pairs(target.guards) do removeGuard(guard) end
	end
end

widget.UnitTaken = widget.UnitDestroyed

function widget:UnitDamaged(id)
	local target, guard = targets[id], guards[id]
	if target then target.underFireUntil = Spring.GetGameFrame() + 150 end
	if guard and guard.angle then guard.target.underFireUntil = Spring.GetGameFrame() + 150 end
end

local function byAngle(a, b)
	return a.order < b.order
end

local function assignSlots(target, slots, tx, tz)
	-- Sort once on membership/heading changes, instead of searching every
	-- remaining slot for every guard. Keep the angular order around the target.
	local step = circle / #slots
	local volume = 0
	for i = 1, #slots do
		local guard = slots[i]
		volume = volume + guard.size
		local angle = guard.angle or atan2(tz - guard.z, guard.x - tx)
		guard.order = (angle - target.angle + step * 0.5) % circle
	end
	if #slots > 1 then table.sort(slots, byAngle) end
	for i = 1, #slots do
		slots[i].angle = target.angle + (i - 1) * step
	end
	target.distance = target.radius + max(100, ceil(volume / 7.5))
	target.reslot = false
end

local function updateTarget(target, frame, ids, orders)
	local tx, _, tz = GetUnitPosition(target.id)
	if not tx then return end
	local vx, vz = 0, 0
	if target.mobile then
		vx, _, vz = Spring.GetUnitVelocity(target.id)
		tx, tz = constrain(tx + vx * 30, tz + vz * 30)
	end
	local underFire = target.underFireUntil and frame <= target.underFireUntil
	local slots, follow = {}, {}
	for id, guard in pairs(target.guards) do
		local x, _, z = GetUnitPosition(id)
		if x and not Spring.GetUnitNoSelect(id) and (not guard.holdUntil or frame >= guard.holdUntil) then
			if guard.pending and frame >= guard.expires then guard.pending = nil end
			if distanceSq(x, z, tx, tz) > 9 * target.distance * target.distance then
				if guard.angle then
					guard.angle = nil
					target.reslot = true
				end
				setMoveState(guard, 0)
				if not guard.pending and GetUnitCurrentCommand(id) ~= CMD.GUARD then
					follow[#follow + 1] = id
					guard.pending, guard.expires = CMD.GUARD, frame + 150
				end
			else
				setMoveState(guard, underFire and 2 or 1)
				if not guard.angle then target.reslot = true end
				guard.x, guard.z = x, z
				slots[#slots + 1] = guard
			end
		end
	end
	if #follow > 0 then batch.same(follow, CMD.GUARD, {target.id}, 0) end
	if #slots == 0 then
		target.distance = target.radius + 100
		return
	end
	if #slots < 3 and (vx ~= 0 or vz ~= 0) then
		local angle = atan2(-vz, vx)
		if angle ~= target.angle then target.angle, target.reslot = angle, true end
	end
	if target.reslot then assignSlots(target, slots, tx, tz) end
	local distance = target.distance * (underFire and 0.75 or 1)
	for i = 1, #slots do
		local guard = slots[i]
		if not guard.pending then
			local mx, mz = constrain(tx + distance * cos(guard.angle), tz - distance * sin(guard.angle))
			local cmd, _, _, x, _, z = GetUnitCurrentCommand(guard.id)
			local tolerance = guard.size
			if cmd == CMD.GUARD then
				-- Seat the guard in its slot before switching to the wider
				-- tolerance used to avoid reissuing a move for small drifts.
				tolerance = guard.size * 0.5
			elseif cmd == CMD.ATTACK then
				tolerance = guard.combatRadius * (underFire and 0.25 or 0.75)
			end
			if distanceSq(guard.x, guard.z, mx, mz) > tolerance * tolerance
					and not (cmd == CMD.MOVE and distanceSq(x, z, mx, mz) <= guard.size * guard.size) then
				ids[#ids + 1] = guard.id
				orders[#orders + 1] = {CMD.MOVE, {mx, Spring.GetGroundHeight(mx, mz), mz}, 0}
				guard.pending, guard.expires = CMD.MOVE, frame + 150
				guard.mx, guard.mz = mx, mz
			end
		end
	end
end

function widget:GameFrame(frame)
	if WG.catchingUp then return end
	if frame % 30 == 0 and next(targets) then
		local ids, orders = {}, {}
		for _, target in pairs(targets) do updateTarget(target, frame, ids, orders) end
		if #ids > 0 then batch.paired(ids, orders) end
	end
	if next(stateChanges) then flushStates() end
end
