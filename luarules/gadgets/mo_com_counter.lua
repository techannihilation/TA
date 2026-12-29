function gadget:GetInfo()
	--  loaded by default?
	return {
		name = "Com Counter",
		desc = "Tells each team the total number of commanders alive in enemy allyteams",
		author = "Bluestone",
		date = "08/03/2014",
		license = "Horses",
		layer = 0,
		enabled = true
	}
end

-------------------------------------------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------------------------------------------

local enabled = (tostring(Spring.GetModOptions().mo_enemycomcount) == "1") or false
if not enabled then return false end
if not (gadgetHandler:IsSyncedCode()) then return false end --synced only
local teamComs = {} -- commanders owned by each team
local comDefs = VFS.Include("luarules/configs/comDefIDs.lua")

local visibility = {private = true, allied = false}
local allyByTeam = {}

local function UpdateCount()
	local total, byAlly = 0, {}
	for teamID, count in pairs(teamComs) do
		local ally = Spring.GetTeamAllyTeamID(teamID)
		allyByTeam[teamID] = ally
		byAlly[ally] = (byAlly[ally] or 0) + count
		total = total + count
	end
	for teamID in pairs(teamComs) do
		Spring.SetTeamRulesParam(teamID, "enemyComCount", total - byAlly[allyByTeam[teamID]], visibility)
	end
end

function gadget:Initialize()
	local teamList = Spring.GetTeamList()
	for _, teamID in ipairs(teamList) do
		local newCount = 0

		for commanders in pairs(comDefs) do
			newCount = newCount + Spring.GetTeamUnitDefCount(teamID, commanders)
		end
		teamComs[teamID] = newCount
	end
	UpdateCount()
end

function gadget:UnitCreated(unitID, unitDefID, teamID)
	if comDefs[unitDefID] then
		if not teamComs[teamID] then
			teamComs[teamID] = 0
		end
		teamComs[teamID] = teamComs[teamID] + 1
		UpdateCount()
	end
end

function gadget:UnitDestroyed(unitID, unitDefID, teamID)
	if comDefs[unitDefID] then
		if not teamComs[teamID] then
			teamComs[teamID] = 0
		end
		teamComs[teamID] = teamComs[teamID] - 1
		UpdateCount()
	end
end

function gadget:UnitGiven(unitID, unitDefID, newTeam, oldTeam)
	if comDefs[unitDefID] then
		teamComs[newTeam] = teamComs[newTeam] + 1
		teamComs[oldTeam] = teamComs[oldTeam] - 1
		UpdateCount()
	end
end