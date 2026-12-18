
function gadget:GetInfo()
	return {
		name      = 'Prevent Excessive Share',
		desc      = 'Prevents sharing more resources than the receiver can hold',
		author    = 'Niobium',
		date      = 'April 2012',
		license   = 'GNU GPL, v2 or later',
		-- Run after mo_noshare and Take Manager before sending any capped transfer.
		layer     = 2,
		enabled   = true
	}
end

----------------------------------------------------------------
-- Synced only
----------------------------------------------------------------
if not gadgetHandler:IsSyncedCode() then
	return false
end

----------------------------------------------------------------
-- Callins
----------------------------------------------------------------
-- Player requests use short names and the Take Manager uses full names.
local resourceNames = {m = "metal", e = "energy", metal = "metal", energy = "energy"}

function gadget:AllowResourceTransfer(senderTeamId, receiverTeamId, resourceType, amount)
    local resourceName = resourceNames[resourceType]
    if not resourceName then return true end

    local current, storage, _, _, _, threshold = Spring.GetTeamResources(receiverTeamId, resourceName)
    local maxShare = storage * threshold - current
    if amount <= maxShare then return true end

    -- Replace an oversized request with one direct transfer, then deny the original.
    if maxShare > 0 then
        Spring.ShareTeamResource(senderTeamId, receiverTeamId, resourceName, maxShare)
    end
    return false
end
