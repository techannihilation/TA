function gadget:GetInfo()
	return {
		name = "Disable build options",
		desc = "",
		author = "[MOL]",
		date = "2022",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = true
	}
end

if not gadgetHandler:IsSyncedCode() then return end

local disableCmds = {
	CMD.TIMEWAIT, CMD.DEATHWAIT, CMD.SQUADWAIT, CMD.GATHERWAIT,
	CMD.LOAD_ONTO, CMD.SETBASE,
}

local RemoveUnitCmdDesc = Spring.RemoveUnitCmdDesc
local FindUnitCmdDesc = Spring.FindUnitCmdDesc
local passiveBuildings = {}

local function removeCommand(unitID, cmdID)
	local index = FindUnitCmdDesc(unitID, cmdID)
	if index then RemoveUnitCmdDesc(unitID, index) end
end

local function hideQueueCommands(unitID)
	removeCommand(unitID, CMD.STOP)
	removeCommand(unitID, CMD.REPEAT)
	removeCommand(unitID, CMD.WAIT)
end

function gadget:Initialize()
	-- Morph runs at layer -1 and uses Wait to pause an upgrade.
	local morphs = GG.MorphInfo or {}
	for id, def in pairs(UnitDefs) do
		if def.isImmobile and not def.isBuilder and not def.isFactory and not def.isTransport
				and #def.weapons == 0 and not morphs[id] and def.name ~= "portal" then
			passiveBuildings[id] = true
		end
	end
	for _, unitID in ipairs(Spring.GetAllUnits()) do
		if passiveBuildings[Spring.GetUnitDefID(unitID)] then hideQueueCommands(unitID) end
	end
end

function gadget:UnitCreated(unitID, unitDefID)
	for i = 1, #disableCmds do
		removeCommand(unitID, disableCmds[i])
	end
	if passiveBuildings[unitDefID] then
		hideQueueCommands(unitID)
	end
end
