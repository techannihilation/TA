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
		eligibleByDef[unitDefID] = eligible
	end
	if not eligible then return end

	local _, moveState = getUnitStates(unitID, false)
	if moveState and moveState ~= 0 then
		idle[unitID] = unitDefID
		idleCount = idleCount + 1
	end
end

local function removeIdle(_, unitID)
	if idle[unitID] then
		idle[unitID] = nil
		idleCount = idleCount - 1
	end
end

widget.UnitCommand = removeIdle
widget.UnitDestroyed = removeIdle
widget.UnitTaken = removeIdle

-- Each pair costs 14 bytes plus a shared 17-byte header. Recoil limits messages to 8192 bytes.
local batchSize = 512
local ids, orders, orderPool = {}, {}, {}

local function sendBatch(count)
	for i = count + 1, #ids do
		ids[i], orders[i] = nil, nil
	end
	giveOrders(ids, orders, true)
end

function widget:GameFrame(frame)
	if idleCount == 0 then
		recovering = false
		return
	end
	if WG.catchingUp then
		recovering = true
		return
	end
	if frame < nextOrderFrame then return end

	local count = 0
	local immobile = WG.immobileBuilderDefs
	-- Recoil drops unselectable IDs without dropping their paired orders.
	for unitID, defID in pairs(idle) do
		if (immobile and immobile[defID]) or (recovering and Spring.GetUnitCommandCount(unitID) ~= 0) then
			removeIdle(self, unitID)
		elseif not isUnitSelected(unitID) and getUnitNoSelect(unitID) == false then
			local x, y, z = getUnitPosition(unitID)
			if x then
				count = count + 1
				local order = orderPool[count]
				if not order then
					order = { CMD_FIGHT, {}, 0 }
					orderPool[count] = order
				end
				local pos = order[2]
				pos[1], pos[2], pos[3] = x, y, z
				ids[count], orders[count] = unitID, order
				-- Spread the first live pass over multiple frames and do not
				-- retry an order while waiting for the server to echo it.
				if recovering then
					removeIdle(self, unitID)
					if count == 64 and idleCount > 0 then
						sendBatch(count)
						return
					end
				end
				if count == batchSize then
					sendBatch(count)
					count = 0
				end
			end
		end
	end
	if count > 0 then sendBatch(count) end
	recovering = false
	-- An empty second must not delay the first unit that becomes idle mid-second.
	nextOrderFrame = frame - frame % framesPerSecond + framesPerSecond
end
