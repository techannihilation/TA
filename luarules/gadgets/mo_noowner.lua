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
		layer     = 0,
		enabled   = true
	}
end

--------------------------------------------------------------------------------
-- EARLY OUT (unsynced / modoption disabled)
--------------------------------------------------------------------------------

if not gadgetHandler:IsSyncedCode() then
	return
end

if not Spring.GetModOptions().mo_noowner then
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

	local players     = GetPlayerList(teamID) or {}
	local noneControl = true
	local allResigned = #players > 0

	for _, pID in ipairs(players) do
		local _, active, spectating = GetPlayerInfo(pID, false)
		if active and not spectating then
			return false, false
		end
		if not spectating then
			allResigned = false
		end
	end

	local aiID, _, hostID = GetAIInfo(teamID)
	if aiID ~= nil then
		allResigned = false
		if hostID then
			local _, hostActive = GetPlayerInfo(hostID, false)
			if hostActive then
				noneControl = false
			end
		end
	end

	return noneControl, allResigned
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
	-- finish off teams already marked dead
	for tID in pairs(teamsQueuedToDie) do
		destroyTeamUnits(tID, frame)
		teamsQueuedToDie[tID] = nil
	end

	-- detect new drops or reconnections
	for _, teamID in ipairs(GetTeamList()) do
		if not deadTeam[teamID] then
			local noneControl, allResigned = getTeamControlState(teamID)

			if noneControl then
				if allResigned then
					destroyTeamUnits(teamID, frame)
				elseif not droppedTeamFrame[teamID] then
					droppedTeamFrame[teamID] = frame
				end

			elseif droppedTeamFrame[teamID] then
				droppedTeamFrame[teamID] = nil
			end
		end
	end

	-- expire grace periods
	for teamID, startFrame in pairs(droppedTeamFrame) do
		local grace = (startFrame < EARLY_DROP_END) and EARLY_GRACE or LATE_GRACE
		if frame - startFrame > grace then
			destroyTeamUnits(teamID, frame)
		end
	end
end

function gadget:AllowUnitTransfer(_, _, _, newTeam)
	return not deadTeam[newTeam]
end

function gadget:GameOver()
	gadgetHandler:RemoveGadget()
end
