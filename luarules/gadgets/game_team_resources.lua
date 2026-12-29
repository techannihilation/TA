
function gadget:GetInfo()
	return {
		name      = 'Team Resourcing',
		desc      = 'Sets up team resources',
		author    = 'Niobium',
		date      = 'May 2011',
		license   = 'GNU GPL, v2 or later',
		layer     = 1, -- deposit after Initial Spawn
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
local startingAmount = VFS.Include("common/starting_resources.lua")
local grants = {}

function gadget:Initialize()
    if Spring.GetGameFrame() > 0 then return end
    local options = Spring.GetModOptions()
    local commanderStorage = options.mo_storageowner == "com"
    local players = {}
    if GG.coopMode then
        for _, player in ipairs(Spring.GetPlayerList()) do
            local _, _, spectator, team = Spring.GetPlayerInfo(player)
            if not spectator then players[team] = (players[team] or 0) + 1 end
        end
    end
    for _, team in ipairs(Spring.GetTeamList()) do
        if team ~= Spring.GetGaiaTeamID() then
            local count = players[team] or 1
            local metal = startingAmount(options.startmetal, count)
            local energy = startingAmount(options.startenergy, count)
            Spring.SetTeamResource(team, "ms", commanderStorage and 20 * count or metal)
            Spring.SetTeamResource(team, "es", commanderStorage and 20 * count or energy)
            grants[team] = {metal = metal, energy = energy}
        end
    end
end

function gadget:GameStart()
    -- SetTeamResource clips balances to storage. Commanders now contribute their capacity.
    for team, amount in pairs(grants) do
        Spring.SetTeamResource(team, "m", amount.metal)
        Spring.SetTeamResource(team, "e", amount.energy)
    end
    grants = {}
end

function gadget:TeamDied(teamID)
	Spring.SetTeamShareLevel(teamID, 'metal', 0)
	Spring.SetTeamShareLevel(teamID, 'energy', 0)
end


