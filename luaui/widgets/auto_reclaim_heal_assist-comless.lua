-----------------------------------
-- Author: Johan Hanssen Seferidis
-- Modifier: Capob
--
-- FIGHT at the unit's own position lets Recoil choose nearby work.
-- Leave selected units pending until deselection or a new command.
-------------------------------------------------------------------------------------

function widget:GetInfo()
	return {
		name = "Auto Reclaim/Heal/Assist-Comless",
		desc = "Makes idle unselected builders/rez/com/nanos to reclaim metal if metal bar is not full, repair nearby units and assist in building",
		author = "Pithikos-modified by nixtux",
		date = "Nov 21, 2010",
		license = "GPLv3",
		layer = 0,
		enabled = true
	}
end

--------------------------------------------------------------------------------------
local getUnitStates = Spring.GetUnitStates
local getUnitPosition = Spring.GetUnitPosition
local getUnitNoSelect = Spring.GetUnitNoSelect
local isUnitSelected = Spring.IsUnitSelected
local giveOrders = Spring.GiveOrderArrayToUnitArray
local CMD_FIGHT = CMD.FIGHT
local framesPerSecond = Game.gameSpeed
local nextOrderFrame = framesPerSecond

local myTeamID
local eligibleByDef = {}
local reachByUnit = {}
local pending, remaining = {}, 0
local cells, tiles = {}, {}
local idle = {}
local idleCount = 0
local recovering = false

function widget:PlayerChanged()
	if Spring.GetSpectatingState() and Spring.GetGameFrame() > 0 then
		widgetHandler:RemoveWidget(self)
		return
	end
	local teamID = Spring.GetMyTeamID()
	if teamID ~= myTeamID then
		myTeamID = teamID
		idle, idleCount = {}, 0
		reachByUnit, remaining = {}, 0
		recovering = false
	end
end

widget.Initialize = widget.PlayerChanged
widget.GameStart = widget.PlayerChanged

function widget:UnitIdle(unitID, unitDefID, unitTeam)
	if unitTeam ~= myTeamID or idle[unitID] then return end
	-- ImmobileBuilder owns the offset META fight while it is active.
	if WG.immobileBuilderDefs and WG.immobileBuilderDefs[unitDefID] then return end

	local eligible = eligibleByDef[unitDefID]
	if eligible == nil then
		local ud = UnitDefs[unitDefID]
		eligible = not (ud.isFactory or ud.canManualFire)
			and (ud.canReclaim or ud.canRepair or ud.canCapture)
			and { range = ud.buildDistance, armed = ud.canAttack and #ud.weapons > 0 } or false
		eligibleByDef[unitDefID] = eligible
	end
	if not eligible then return end

	local _, moveState = getUnitStates(unitID, false)
	if moveState and moveState ~= 0 then
		idle[unitID] = unitDefID
		-- Armed builders can also engage enemies with FIGHT.
		reachByUnit[unitID] = not eligible.armed and (eligible.range + 300 * moveState)
		idleCount = idleCount + 1
	end
end

local function removeIdle(_, unitID)
	if idle[unitID] then
		idle[unitID] = nil
		reachByUnit[unitID] = nil
		idleCount = idleCount - 1
	end
end

widget.UnitCommand = removeIdle
widget.UnitDestroyed = removeIdle
widget.UnitTaken = removeIdle

-- Only rule out empty areas. Recoil still chooses all targets and handles
-- resource limits, allied assistance, reclaim priorities and combat.
-- Rounded up from TechA's largest model radius (681) and centre offset (285).
-- Avoid loading every model in LuaUI just to calculate these margins.
local radiusMargin, centreMargin = 704, 320
local cellSize = 1536
local halfDiagonal = math.ceil(cellSize / math.sqrt(2))
local maxCandidates = 32
local floor = math.floor
local getUnitHealth = Spring.GetUnitHealth

-- Adjacent searches overlap. Read each tile once per pass, including allies.
local function damagedUnits(cx, cz)
	local key = cx + cz * 65536
	if tiles[key] then return tiles[key] end
	local x, z = cx * cellSize, cz * cellSize
	-- Recoil checks both pos and midPos, which can straddle a tile boundary.
	local units = Spring.GetUnitsInRectangle(x - centreMargin, z - centreMargin,
		x + cellSize + centreMargin, z + cellSize + centreMargin, Spring.ALLY_UNITS)
	local damaged = {}
	for i = 1, #units do
		local id = units[i]
		local hp, maxHP = getUnitHealth(id)
		if hp and hp < maxHP then
			local tx, _, tz = getUnitPosition(id)
			if floor(tx / cellSize) == cx and floor(tz / cellSize) == cz then
				damaged[#damaged+1] = {tx, tz, Spring.GetUnitRadius(id)}
				if #damaged == maxCandidates then break end
			end
		end
	end
	tiles[key] = damaged
	return damaged
end

local function scanCell(cx, cz, range)
	local candidates = { range = range }
	local x, z = (cx + 0.5) * cellSize, (cz + 0.5) * cellSize
	local radius = range + halfDiagonal
	-- Lua tests unit centres. Include neighbouring tiles for large structures.
	local margin = math.ceil((range + radiusMargin) / cellSize)
	for i = cx - margin, cx + margin do
		for j = cz - margin, cz + margin do
			local targets = damagedUnits(i, j)
			for k = 1, #targets do
				candidates[#candidates+1] = targets[k]
				if #candidates == maxCandidates then return candidates end
			end
		end
	end
	local features = Spring.GetFeaturesInCylinder(x, z, radius)
	for i = 1, #features do
		local id = features[i]
		local fd = FeatureDefs[Spring.GetFeatureDefID(id)]
		if fd and fd.reclaimable and fd.autoreclaim then
			local tx, _, tz = Spring.GetFeaturePosition(id)
			candidates[#candidates+1] = {tx, tz, Spring.GetFeatureRadius(id)}
			if #candidates == maxCandidates then return candidates end
		end
	end
	return candidates
end

local function hasWork(x, z, range)
	if not range then return true end
	-- The previous fight segment can offset Recoil's search centre by 96.
	range = range + 96
	local cx, cz = floor(x / cellSize), floor(z / cellSize)
	local key = cx + cz * 65536
	local list = cells[key]
	if not list or list.range < range then
		list = scanCell(cx, cz, range)
		cells[key] = list
	end
	-- Bound Lua work in busy areas, even when thousands of units need repair.
	if #list == maxCandidates then return true end
	for i = 1, #list do
		local t = list[i]
		local dx, dz, r = t[1] - x, t[2] - z, range + t[3]
		if dx*dx + dz*dz <= r*r then return true end
	end
	return false
end

-- Each pair costs 14 bytes plus a shared 17-byte header. Recoil limits messages to 8192 bytes.
local batchSize = 512
local ids, orders, orderPool = {}, {}, {}

function widget:GameFrame(frame)
	if idleCount == 0 then
		remaining, recovering = 0, false
		return
	end
	if WG.catchingUp then
		remaining, recovering = 0, true
		return
	end
	if remaining == 0 then
		if frame < nextOrderFrame then return end
		nextOrderFrame = frame - frame % framesPerSecond + framesPerSecond
		-- Share searches for one pass only. New work must wake idle builders.
		cells, tiles = {}, {}
		for unitID in pairs(idle) do
			remaining = remaining + 1
			pending[remaining] = unitID
		end
	end

	local count = 0
	local limit = recovering and 64 or batchSize
	local immobile = WG.immobileBuilderDefs
	-- Recheck the live idle set and selection as each batch is sent.
	while remaining > 0 and count < limit do
		local unitID = pending[remaining]
		remaining = remaining - 1
		local defID = idle[unitID]
		if defID and ((immobile and immobile[defID]) or (recovering and Spring.GetUnitCommandCount(unitID) ~= 0)) then
			removeIdle(self, unitID)
		elseif defID then
			local x, y, z = getUnitPosition(unitID)
			if x and hasWork(x, z, reachByUnit[unitID]) and not isUnitSelected(unitID) and getUnitNoSelect(unitID) == false then
				count = count + 1
				local order = orderPool[count]
				if not order then
					order = { CMD_FIGHT, {}, 0 }
					orderPool[count] = order
				end
				local pos = order[2]
				pos[1], pos[2], pos[3] = x, y, z
				ids[count], orders[count] = unitID, order
				if recovering then removeIdle(self, unitID) end
			end
		end
	end
	if count > 0 then
		for i = count + 1, #ids do
			ids[i], orders[i] = nil, nil
		end
		giveOrders(ids, orders, true)
	end
	if remaining == 0 then recovering = false end
end
