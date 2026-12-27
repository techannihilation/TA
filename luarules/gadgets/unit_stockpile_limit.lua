function gadget:GetInfo()
	return {
		name = 'Stockpile limit control',
		desc = 'Limits ready and queued strategic missiles and anti-nukes',
		author = 'Bluestone Skymyj',
		date = '01/11/2021',
		license = 'WTFPL',
		version = 'v1.0',
		layer = 0,
		enabled = true
	}
end

if not gadgetHandler:IsSyncedCode() then return end

local limits = VFS.Include("LuaRules/Configs/stockpile_limits.lua")
local bitAnd = math.bit_and
local CMD_STOCKPILE = CMD.STOCKPILE
local CMD_INSERT = CMD.INSERT
local GetUnitStockpile = Spring.GetUnitStockpile
local GiveOrderToUnit = Spring.GiveOrderToUnit

function gadget:AllowCommand(unitID, unitDefID, teamID, cmdID, cmdParams, cmdOptions)
	if cmdID ~= CMD_STOCKPILE and (cmdID ~= CMD_INSERT or cmdParams[2] ~= CMD_STOCKPILE) then
		return true
	end

	local limit = limits[unitDefID]
	if not limit then return true end

	local options = cmdID == CMD_INSERT and cmdParams[3] or cmdOptions.coded
	if bitAnd(options, CMD.OPT_RIGHT) ~= 0 then return true end

	local stock, queued = GetUnitStockpile(unitID)
	local remaining = limit - stock - queued
	if remaining <= 0 then return false end

	local amount = bitAnd(options, CMD.OPT_SHIFT) ~= 0 and 5 or 1
	if bitAnd(options, CMD.OPT_CTRL) ~= 0 then amount = amount * 20 end
	if amount <= remaining then return true end

	-- Fill the remaining slots when a bulk order exceeds capacity.
	for i = 1, remaining do
		GiveOrderToUnit(unitID, CMD_STOCKPILE, {}, 0)
	end
	return false
end
