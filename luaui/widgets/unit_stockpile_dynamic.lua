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

local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")
local limits = VFS.Include("LuaRules/Configs/stockpile_limits.lua")
local getTeam = Spring.GetMyTeamID
local getDef = Spring.GetUnitDefID
local getStockpile = Spring.GetUnitStockpile
local pending, pendingIDs = {}, {}
local recovering = 0

local function setTarget(value)
	local n = tonumber(value)
	if n and n >= 0 and n <= 2147483647 then MaxStockpile = math.floor(n) end
end

function widget:SetConfigData(data)
	setTarget(data.MaxStockpile)
end

function widget:GetConfigData()
	return {MaxStockpile = MaxStockpile}
end

-- Group by the exact deficit, including ammunition already under construction.
-- Only an explicit /stockpilecount may cancel excess manual orders.
local function collect(groups, id, defID, trim)
	local stock, queued = getStockpile(id)
	if not stock then return end
	local target = math.min(MaxStockpile, limits[defID] or MaxStockpile)
	local delta = math.max(-queued, target - stock - queued)
	if delta == 0 or (delta < 0 and not trim) then return end
	local ids = groups[delta]
	if not ids then
		ids = {}
		groups[delta] = ids
	end
	ids[#ids + 1] = id
end

local function send(groups)
	for delta, ids in pairs(groups) do
		local orders = {}
		local right = delta < 0 and CMD.OPT_RIGHT or 0
		local remaining = math.abs(delta)
		while remaining > 0 do
			local amount, flags = 1, 0
			if remaining >= 100 then
				amount, flags = 100, CMD.OPT_CTRL + CMD.OPT_SHIFT
			elseif remaining >= 20 then
				amount, flags = 20, CMD.OPT_CTRL
			elseif remaining >= 5 then
				amount, flags = 5, CMD.OPT_SHIFT
			end
			orders[#orders + 1] = {CMD.STOCKPILE, {}, right + flags}
			remaining = remaining - amount
		end
		batch.queue(ids, orders)
	end
end

-- A unit may be created, transferred or fire several times in one frame.
local function refill(id)
	-- Live events take precedence over a stale entry in the reconnect backlog.
	local index = pending[id]
	if index and (WG.catchingUp or index > recovering) then return end
	local slot = #pendingIDs + 1
	pending[id], pendingIDs[slot] = slot, id
	if WG.catchingUp then recovering = slot end
end

function widget:GameFramePost()
	local last = #pendingIDs
	if last == 0 then return end
	if WG.catchingUp then return end

	-- Drain up to four historical units per frame alongside all live events.
	local groups, team = {}, getTeam()
	local first = math.max(1, recovering - 3)
	for i = first, last do
		local id = pendingIDs[i]
		pendingIDs[i] = nil
		if pending[id] == i then
			pending[id] = nil
			local defID = getDef(id)
			if defID and UnitDefs[defID].canStockpile and Spring.GetUnitTeam(id) == team then
				collect(groups, id, defID, false)
			end
		end
	end
	recovering = first - 1
	send(groups)
end

local function updateAll(trim)
	local groups = {}
	if trim then pending, pendingIDs, recovering = {}, {}, 0 end
	for _, id in ipairs(Spring.GetTeamUnits(getTeam())) do
		local defID = getDef(id)
		if defID and UnitDefs[defID].canStockpile then
			if WG.catchingUp and not trim then
				refill(id)
			else
				collect(groups, id, defID, trim)
			end
		end
	end
	send(groups)
end

local function changeTarget(_, _, words)
	setTarget(words[1])
	Spring.Echo("Automatic stockpile set to " .. MaxStockpile)
	updateAll(true)
end

function widget:Initialize()
	if Spring.GetSpectatingState() and (Spring.IsReplay() or Spring.GetGameFrame() > 0) then
		widgetHandler:RemoveWidget(self)
		return
	end
	widgetHandler:AddAction("stockpilecount", changeTarget, nil, "t")
	updateAll(false)
end

function widget:GameStart()
	if Spring.GetSpectatingState() then widgetHandler:RemoveWidget(self) end
end

function widget:PlayerChanged()
	if Spring.GetGameFrame() > 0 then self:GameStart() end
end

function widget:UnitCreated(id, defID, team)
	if defID and UnitDefs[defID].canStockpile and team == getTeam() then refill(id) end
end

widget.UnitGiven = widget.UnitCreated
widget.StockpileChanged = widget.UnitCreated
