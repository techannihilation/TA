--------------------------------------------------------------------------------
--  mo_noowner.lua - destroys (or erases) abandoned teams in FFA
--  Updated for Spring / Recoil 105+ (June 2025)                     v2.0
--------------------------------------------------------------------------------

function gadget:GetInfo()
	return {
		name      = "mo_noowner",
		desc      = "No-owner mode for FFA games - removes abandoned teams",
		author    = "TheFatController",
		date      = "08 Jun 2025",
		license   = "GNU GPL v2+",
		layer     = -1, -- settle all resignations before Game End checks the survivors
		enabled   = true
	}
end

--------------------------------------------------------------------------------
-- EARLY OUT (unsynced / modoption disabled)
--------------------------------------------------------------------------------

if not gadgetHandler:IsSyncedCode() then
	return
end

local options = Spring.GetModOptions()
if not options.mo_noowner then
	return false
end

--------------------------------------------------------------------------------
--  SHALLOW IMPORTS / SHORTCUTS
--------------------------------------------------------------------------------

local GetPlayerInfo       = Spring.GetPlayerInfo
local GetPlayerList       = Spring.GetPlayerList
local GetTeamList         = Spring.GetTeamList
local GetTeamUnits        = Spring.GetTeamUnits
local DestroyUnit         = Spring.DestroyUnit
local GetUnitTransporter  = Spring.GetUnitTransporter
local GetAIInfo           = Spring.GetAIInfo
local GetTeamLuaAI        = Spring.GetTeamLuaAI

--------------------------------------------------------------------------------
--  CONSTANTS (frames)
--------------------------------------------------------------------------------

local FPS             = Game.gameSpeed         -- sim frames per second
local MIN             = 60 * FPS               -- helper: 1 minute in frames
local NOWRECKS_LIMIT  = 5 * MIN                -- no wrecks if team dies early
local EARLY_DROP_END  = 2 * MIN                -- "early" window ends here
local EARLY_GRACE     = 1 * MIN                -- reconnect grace (early)
local LATE_GRACE      = 3 * MIN                -- reconnect grace (late)

--------------------------------------------------------------------------------
--  STATE TABLES
--------------------------------------------------------------------------------

local gaiaID              = Spring.GetGaiaTeamID()
local deadTeam            = {}   -- [teamID] = true    (permanently gone)
local droppedTeamFrame    = {}   -- [teamID] = frame   (first detected drop)
local teamsQueuedToDie    = {}   -- [teamID] = true    (unit kill waiting list)

--------------------------------------------------------------------------------
--  UTILITIES
--------------------------------------------------------------------------------

local function getTeamControlState(teamID)
	if teamID == gaiaID or (GetTeamLuaAI(teamID) or "") ~= "" then
		return false, false
	end

	-- Recoil excludes spectators from a team roster, but keeps disconnected
	-- players in it. A co-op team can still have another controller.
	local players = GetPlayerList(teamID)
	for _, pID in ipairs(players) do
		local _, active = GetPlayerInfo(pID, false)
		if active then return false, false end
	end

	local aiID, _, hostID = GetAIInfo(teamID)
	if aiID then
		local _, hostActive = GetPlayerInfo(hostID, false)
		return not hostActive, false
	end

	return true, #players == 0
end

local function destroyTeamUnits(teamID, atFrame)
	local wipeWrecks = (atFrame < NOWRECKS_LIMIT)
	local units      = GetTeamUnits(teamID)

	for _, uID in ipairs(units) do
		if not GetUnitTransporter(uID) then
			if wipeWrecks then
				DestroyUnit(uID, true, false)
			else
				DestroyUnit(uID)
			end
		end
	end

	deadTeam[teamID] = true
	droppedTeamFrame[teamID] = nil
end

--------------------------------------------------------------------------------
--  CALL-INS
--------------------------------------------------------------------------------

function gadget:TeamDied(teamID)
	teamsQueuedToDie[teamID] = true
end

function gadget:GameFrame(frame)
	for _, teamID in ipairs(GetTeamList()) do
		if not deadTeam[teamID] and not teamsQueuedToDie[teamID] then
			local uncontrolled, resigned = getTeamControlState(teamID)
			if not uncontrolled then
				droppedTeamFrame[teamID] = nil
			else
				local start = droppedTeamFrame[teamID] or frame
				local grace = start < EARLY_DROP_END and EARLY_GRACE or LATE_GRACE
				if resigned or frame - start > grace then
					-- Unit cleanup can leave transported units alive. Register defeat
					-- explicitly so the result never depends on their destruction.
					if options.deathmode ~= "none" then Spring.KillTeam(teamID) end
					teamsQueuedToDie[teamID] = true
				else
					droppedTeamFrame[teamID] = start
				end
			end
		end
	end

	-- KillTeam calls TeamDied synchronously. Clean up each team only once.
	for teamID in pairs(teamsQueuedToDie) do
		destroyTeamUnits(teamID, frame)
		teamsQueuedToDie[teamID] = nil
	end
end

function gadget:AllowUnitTransfer(_, _, _, newTeam)
	return not deadTeam[newTeam]
end

function gadget:GameOver()
	gadgetHandler:RemoveGadget()
end
