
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
local pendingShare
local floatEpsilon = 2 ^ -23

function gadget:AllowResourceTransfer(senderTeamId, receiverTeamId, resourceType, amount)
    
    -- Spring uses 'm' and 'e' instead of the full names that we need, so we need to convert the resourceType
    -- We also check for 'metal' or 'energy' incase Spring decides to use those in a later version
    local resourceName
    if (resourceType == 'm') or (resourceType == 'metal') then
        resourceName = 'metal'
    elseif (resourceType == 'e') or (resourceType == 'energy') then
        resourceName = 'energy'
    else
        -- We don't handle whatever this resource is, allow it
        return true
    end
    
    -- Calculate the maximum amount the receiver can receive
    local rCur, rStor, rPull, rInc, rExp, rShare = Spring.GetTeamResources(receiverTeamId, resourceName)
    local maxShare = rStor * rShare - rCur
    
    if amount > maxShare then
        -- Recoil 2025 checks the capped share synchronously. A float rounding
        -- up must not start another transfer. Other gadgets still run their checks.
        if pendingShare then
            return pendingShare.from == senderTeamId and pendingShare.to == receiverTeamId
                and pendingShare.kind == resourceName and amount <= maxShare * (1 + floatEpsilon)
        end
        if maxShare > 0 then
            pendingShare = {from = senderTeamId, to = receiverTeamId, kind = resourceName}
            Spring.ShareTeamResource(senderTeamId, receiverTeamId, resourceName, maxShare)
            pendingShare = nil
        end
        return false
    end
    
    -- Allow anything we don't explictly block
    return true
end
