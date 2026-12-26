function gadget:GetInfo()
	return {
		name = "UnitScale",
		desc = "Applies the Core model scale on completion",
		author = "Silver",
		date = "15.09.2024",
		license = "GNU GPL, v2 or later",
		layer = 0,
		version = "1.1",
		enabled = true,
	}
end

if not gadgetHandler:IsSyncedCode() then
	return false
end

-- The unit definition already contains the full-size collision volume.
local coreDefID = UnitDefNames.core_core.id

function gadget:UnitFinished(unitID, unitDefID)
	if unitDefID ~= coreDefID then return end
	local base = Spring.GetUnitRootPiece(unitID)
	if base then
		local matrix = {Spring.GetUnitPieceMatrix(unitID, base)}
		matrix[1], matrix[6], matrix[11] = 1.5, 1.5, 1.5
		Spring.SetUnitPieceMatrix(unitID, base, matrix)
	end
end
