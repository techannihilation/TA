function gadget:GetInfo()
	return {
		name = "Command Force Move",
		desc = "Move directly to a position, pushing light obstacles aside.",
		author = "[MOL]", -- based on "Command Raw Move" by xponen, GoogleFrog
		date = "2022",
		version = "0.2",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = true,
	}
end

local CMD_FORCE_MOVE = Spring.Utilities.CMD.FORCE_MOVE

if not gadgetHandler:IsSyncedCode() then
	function gadget:Initialize()
		gadgetHandler:RegisterCMDID(CMD_FORCE_MOVE)
		Spring.SetCustomCommandDrawData(CMD_FORCE_MOVE, "forcemove", {0.5, 0.1, 0.8, 0.9}, false)
		Spring.AssignMouseCursor("forcemove", "cursormove", true, true)
	end
	return
end

local range = 48
local velocity = 2.2
local maxX, maxZ = Game.mapSizeX - 1, Game.mapSizeZ - 1
local canMoveDefs, protectedFeatures = {}, {}
local GetFeatureDefID = Spring.GetFeatureDefID
local GetFeatureMass = Spring.GetFeatureMass
local GetFeaturesInCylinder = Spring.GetFeaturesInCylinder
local GetUnitDirection = Spring.GetUnitDirection
local GetUnitMass = Spring.GetUnitMass
local GetUnitPosition = Spring.GetUnitPosition
local GetUnitRadius = Spring.GetUnitRadius
local SetFeatureMoveCtrl = Spring.SetFeatureMoveCtrl
local SetFeatureVelocity = Spring.SetFeatureVelocity
local SetUnitMoveGoal = Spring.SetUnitMoveGoal

local moveCmdDesc = {
	id = CMD_FORCE_MOVE,
	type = CMDTYPE.ICON_MAP,
	name = "Force\n Move",
	cursor = "Move",
	action = "forcemove",
	tooltip = "Ctrl+Alt+RMB moves directly to a position, pushing light obstacles aside.",
}

function gadget:UnitCreated(unitID, unitDefID)
	if canMoveDefs[unitDefID] then
		Spring.InsertUnitCmdDesc(unitID, moveCmdDesc)
	end
end

function gadget:Initialize()
	gadgetHandler:RegisterCMDID(CMD_FORCE_MOVE)
	for id, ud in ipairs(UnitDefs) do
		if ud.canMove and not ud.isImmobile and not ud.canFly and not ud.isFactory then
			canMoveDefs[id] = true
		end
		if ud.tooltip:find("Perimeter Defense", 1, true) then
			local wreck = FeatureDefNames[ud.wreckName]
			if wreck then protectedFeatures[wreck.id] = true end
		end
	end
	for _, unitID in ipairs(Spring.GetAllUnits()) do
		if not Spring.FindUnitCmdDesc(unitID, CMD_FORCE_MOVE) then
			self:UnitCreated(unitID, Spring.GetUnitDefID(unitID))
		end
	end
end

-- The command button can send a move to a mixed selection. Reject it before
-- it replaces the queue of an aircraft, a factory or another ineligible unit.
function gadget:AllowCommand(unitID, unitDefID, teamID, cmdID)
	return cmdID ~= CMD_FORCE_MOVE or canMoveDefs[unitDefID] == true
end

function gadget:CommandFallback(unitID, unitDefID, teamID, cmdID, params)
	if cmdID ~= CMD_FORCE_MOVE then return false end

	-- Raw movement bypasses the engine's map bounds check. Commands inserted
	-- into an existing queue also reach this point without AllowCommand.
	local x, y, z = params[1], params[2], params[3]
	if not (canMoveDefs[unitDefID] and #params == 3 and x >= 0 and x <= maxX
			and z >= 0 and z <= maxZ and math.abs(y) < math.huge) then
		return true, true
	end

	local unitX, _, unitZ = GetUnitPosition(unitID)
	local arrived = math.abs(unitX - x) < range and math.abs(unitZ - z) < range
	-- Reapply the current queue head on slow updates so Wait and inserted orders
	-- can interrupt and resume a move without stale per-unit state.
	SetUnitMoveGoal(unitID, x, y, z, range, nil, not arrived)
	if arrived then return true, true end

	local dirX, _, dirZ = GetUnitDirection(unitID)
	local radius = GetUnitRadius(unitID) * 1.25
	local features = GetFeaturesInCylinder(unitX + radius * dirX, unitZ + radius * dirZ, radius)
	if #features > 0 then
		local pushMass = GetUnitMass(unitID) * 2.5
		for i = 1, #features do
			local featureID = features[i]
			if not protectedFeatures[GetFeatureDefID(featureID)] and pushMass > GetFeatureMass(featureID) then
				SetFeatureMoveCtrl(featureID, false, 1, 1, 1, 1, 1, 1, 1, 1, 1)
				SetFeatureVelocity(featureID, dirX * velocity, 1, dirZ * velocity)
			end
		end
	end
	return true, false
end
