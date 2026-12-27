-------------------------------------------------------------------------------
--           DO WHAT THE FUCK YOU WANT TO PUBLIC LICENSE
--                   Version 2, December 2004
--
--Copyright (C) 2009 BrainDamage
--Everyone is permitted to copy and distribute verbatim or modified
--copies of this license document, and changing it is allowed as long
--as the name is changed.
--
--           DO WHAT THE FUCK YOU WANT TO PUBLIC LICENSE
--  TERMS AND CONDITIONS FOR COPYING, DISTRIBUTION AND MODIFICATION
--
-- 0. You just DO WHAT THE FUCK YOU WANT TO.
-------------------------------------------------------------------------------

local MaxStockpile = 10	-- set this to desired stockpile levels

function widget:GetInfo()
  return {
    name      = "Stockpiler (dynamic)",
    desc      = "Automatically refills ammunition to " .. MaxStockpile .. " in storage",
    author    = "BD",
    date      = "tomorrow",
    license   = "WTFPL",
    layer     = 0,
    enabled   = true,  --  loaded by default?
  }
end

local GetTeamUnits 		= Spring.GetTeamUnits
local GetMyTeamID		= Spring.GetMyTeamID
local SetUnitGroup		= Spring.SetUnitGroup
local GetSpectatingState= Spring.GetSpectatingState
local GetUnitDefID 		= Spring.GetUnitDefID
local GetUnitStockpile	= Spring.GetUnitStockpile
local GiveOrderToUnit	= Spring.GiveOrderToUnit

function widget:SetConfigData(data)
	MaxStockpile = data.MaxStockpile
	return
end

function widget:GetConfigData()
	return 
	{
		MaxStockpile= MaxStockpile,
	}
end

function ChangeMaxStockPile(_,_,words)
    MaxStockpile = tonumber(words[1]) or MaxStockpile
    Spring.Echo("Automatic stockpile set to" .. MaxStockpile)
	UpdateStockPileAllUnits(true)
end

function maybeRemoveSelf()
    if Spring.GetSpectatingState() and (Spring.GetGameFrame() > 0 or gameStarted) then
        widgetHandler:RemoveWidget(self)
    end
end

function widget:GameStart()
    gameStarted = true
    maybeRemoveSelf()
end

function widget:PlayerChanged(playerID)
    maybeRemoveSelf()
end

function widget:Initialize()
    if Spring.IsReplay() or Spring.GetGameFrame() > 0 then
        maybeRemoveSelf()
    end
    --Spring.SendCommands{"luaui disablewidget Stockpiler"} -- Disable the old stockpiler widget which could conflict
    widgetHandler:AddAction("stockpilecount", ChangeMaxStockPile, nil, "t")

	-- stockpile all existing units
	UpdateStockPileAllUnits()
end

-- Coalesce missed refills by unit, never by historical ammunition count.
local pending, pendingIDs = {}, {}
local function refill(unitID)
	if WG.catchingUp then
		if not pending[unitID] then
			pending[unitID] = true
			pendingIDs[#pendingIDs + 1] = unitID
		end
		return
	end
	pending[unitID] = nil
	DoStockPile(unitID)
end

function widget:GameFrame()
	if #pendingIDs == 0 or WG.catchingUp then return end
	local team = GetMyTeamID()
	-- One refill can require several stockpile commands.
	for i = #pendingIDs, math.max(1, #pendingIDs - 3), -1 do
		local id = pendingIDs[i]
		pendingIDs[i] = nil
		if pending[id] and Spring.GetUnitTeam(id) == team then
			local ud = UnitDefs[GetUnitDefID(id)]
			if ud and ud.canStockpile then DoStockPile(id) end
		end
		pending[id] = nil
	end
end

-- Only an explicit /stockpilecount change may trim manual orders.
function UpdateStockPileAllUnits(trimQueue)
	local allUnits = GetTeamUnits(GetMyTeamID())
	for _, unitID in pairs(allUnits) do
		local unitDefID = GetUnitDefID(unitID)
		local ud = UnitDefs[unitDefID]
		if ( ud and ud.canStockpile ) then
			if trimQueue then
				pending[unitID] = nil
				CancelExcessStockpile(unitID)
				DoStockPile(unitID)
			else
				refill(unitID)
			end
		end
	end
end

function DoStockPile( unitID )
	local stock,queued = GetUnitStockpile(unitID)
	if ( queued and stock ) then
		local count = stock + queued - MaxStockpile
		while ( count < 0 ) do
			if (count < -100) then
				GiveOrderToUnit(unitID, CMD.STOCKPILE, {}, { "ctrl", "shift" })
				count = count + 100
			elseif (count < -20) then
				GiveOrderToUnit(unitID, CMD.STOCKPILE, {}, { "ctrl" })
				count = count + 20
			elseif (count < -5) then
				GiveOrderToUnit(unitID, CMD.STOCKPILE, {}, { "shift" })
				count = count + 5
			else
				GiveOrderToUnit(unitID, CMD.STOCKPILE, {}, { "" })
				count = count + 1
			end
		end
	end
end

function CancelExcessStockpile( unitID )
	local stock,queued = GetUnitStockpile(unitID)
	if ( queued and stock ) then
		local count = stock + queued - MaxStockpile
		while ( count > 0 ) do
			if (count > 100) then
				GiveOrderToUnit(unitID, CMD.STOCKPILE, {}, { "right", "ctrl", "shift" })
				count = count - 100
			elseif (count > 20) then
				GiveOrderToUnit(unitID, CMD.STOCKPILE, {}, { "right", "ctrl" })
				count = count - 20
			elseif (count > 5) then
				GiveOrderToUnit(unitID, CMD.STOCKPILE, {}, { "right", "shift" })
				count = count - 5
			else
				GiveOrderToUnit(unitID, CMD.STOCKPILE, {}, { "right" })
				count = count - 1
			end
		end
	end
end

function widget:UnitCreated(unitID, unitDefID, unitTeam)
	local ud = UnitDefs[unitDefID]
	if ((ud ~= nil) and (unitTeam == GetMyTeamID())) then
		if (ud.canStockpile) then
			refill(unitID)
		end
	end
end

function widget:UnitGiven(unitID, unitDefID, unitTeam)
	widget:UnitCreated(unitID, unitDefID, unitTeam)
end

function widget:UnitCaptured(unitID, unitDefID, unitTeam)
	widget:UnitCreated(unitID, unitDefID, unitTeam)
end

function widget:StockpileChanged(unitID, unitDefID, unitTeam, weaponNum, oldCount, newCount)
	if ( unitTeam == GetMyTeamID() ) then
		refill(unitID)
	end
end

