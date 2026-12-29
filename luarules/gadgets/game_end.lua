--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    game_end.lua
--  brief:   handles trigger conditions for game over
--  author:  Andrea Piras
--
--  Copyright (C) 2010-2013.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function gadget:GetInfo()
	return {
		name      = "Game End",
		desc      = "Handles team/allyteam deaths and declares gameover",
		author    = "Andrea Piras",
		date      = "June, 2013",
		license   = "GNU GPL, v2 or later",
		layer     = 0,
		enabled   = true  --  loaded by default?
	}
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

-- synced only
if (not gadgetHandler:IsSyncedCode()) then
	return false
end

-- In this gadget, an allyteam is declared dead when it no longer has any units
-- Allyteam explosion when no coms are left (killing all remaining units of that allyteam) is implemented in teamcomends.lua

local options = Spring.GetModOptions()
if options.deathmode == "none" then return false end

local GetTeamList = Spring.GetTeamList
local GetTeamInfo = Spring.GetTeamInfo
local AreTeamsAllied = Spring.AreTeamsAllied
local KillTeam = Spring.KillTeam
local allyTeamInfos, teamToAllyTeam, checkEmpty = {}, {}, {}
local graceFrames = 12 * Game.gameSpeed

function gadget:GameOver()
    gadgetHandler:RemoveGadget()
end

function gadget:Initialize()
    local gaia = Spring.GetGaiaTeamID()
    local count = 0
    for _, ally in ipairs(Spring.GetAllyTeamList()) do
        local info = {teams = {}, unitCount = 0, dead = true}
        allyTeamInfos[ally] = info
        for _, team in ipairs(GetTeamList(ally)) do
            if team ~= gaia then
                local _, _, dead, ai = GetTeamInfo(team, false)
                local units = Spring.GetTeamUnitCount(team)
                info.teams[team] = {dead = dead, isAI = ai or (Spring.GetTeamLuaAI(team) or "") ~= ""}
                info.unitCount = info.unitCount + units
                info.dead = info.dead and dead
                teamToAllyTeam[team] = ally
                count = count + 1
            end
        end
    end
    if count < 2 then gadgetHandler:RemoveGadget() end
end

local function IsCandidateWinner(allyTeamID)
    return not allyTeamInfos[allyTeamID].dead
end

local function CheckSingleAllyVictoryEnd()
	local winnerCount = 0
	local candidateWinners = {}
	-- find the last remaining allyteam
	for allyTeamID in pairs(allyTeamInfos) do
		if IsCandidateWinner(allyTeamID) then
			winnerCount = winnerCount + 1
			candidateWinners[#candidateWinners+1] = allyTeamID
		end
	end
	if #candidateWinners > 1 then
		return false
	end
	return candidateWinners
end

local function AreAllyTeamsDoubleAllied(firstAllyTeamID,  secondAllyTeamID)
	-- we need to check for both directions of alliance
	for teamA in pairs(allyTeamInfos[firstAllyTeamID].teams) do
		for teamB in pairs(allyTeamInfos[secondAllyTeamID].teams) do
			if not AreTeamsAllied(teamA, teamB) or not AreTeamsAllied(teamB, teamA) then
				return false
			end 
		end
	end
	return true
end

local function CheckSharedAllyVictoryEnd()
	-- we have to cross check all the alliances
	local candidateWinners = {}
	local winnerCountSquared = 0
	local aliveCount = 0
	for allyTeamA in pairs(allyTeamInfos) do
		if IsCandidateWinner(allyTeamA) then
			aliveCount = aliveCount + 1
			for allyTeamB in pairs(allyTeamInfos) do
				if IsCandidateWinner(allyTeamB) and AreAllyTeamsDoubleAllied(allyTeamA, allyTeamB) then
					-- store both check directions
					-- since we're gonna check if we're allied against ourself, only secondAllyTeamID needs to be stored
					candidateWinners[allyTeamB] =  true
					winnerCountSquared = winnerCountSquared + 1
				end
			end
		end
	end

	if aliveCount*aliveCount ~= winnerCountSquared then
		return false
	end
	
	-- all the allyteams alive are bidirectionally allied against eachother, they are all winners
	local winnersCorrectFormat = {}
	for winner in pairs(candidateWinners) do
		winnersCorrectFormat[#winnersCorrectFormat+1] = winner
	end
	return winnersCorrectFormat

end


-- A dropped controller remains a player. Only explicit resignations make all
-- players spectators. The FFA gadget owns its longer reconnect deadlines.
local function checkControllers(team, state, frame)
    local players = Spring.GetPlayerList(team)
    local allResigned = #players > 0
    for _, player in ipairs(players) do
        local _, active, spectator = Spring.GetPlayerInfo(player, false)
        if not spectator then
            if active then
                state.deadline = nil
                return
            end
            allResigned = false
        end
    end
    state.deadline = state.deadline or (frame + graceFrames)
    if allResigned or frame >= state.deadline then KillTeam(team) end
end

function gadget:GameFrame(frame)
    -- Only evaluate empty alliances after both halves of a transfer have run.
    for ally in pairs(checkEmpty) do
        checkEmpty[ally] = nil
        local info = allyTeamInfos[ally]
        if info.unitCount == 0 then
            for team, state in pairs(info.teams) do
                if not state.dead then KillTeam(team) end
            end
        end
    end
    if not options.mo_noowner and (frame < 30 or frame % 30 == 1) then
        for team, ally in pairs(teamToAllyTeam) do
            local state = allyTeamInfos[ally].teams[team]
            if not state.dead and not state.isAI then checkControllers(team, state, frame) end
        end
    end
    local winners
    if options.shareddynamicalliancevictory then
        winners = CheckSharedAllyVictoryEnd()
    else
        winners = CheckSingleAllyVictoryEnd()
    end
    if winners then Spring.GameOver(winners) end
end

function gadget:TeamDied(team)
    local info = allyTeamInfos[teamToAllyTeam[team]]
    if not info then return end
    info.teams[team].dead = true
    for _, state in pairs(info.teams) do
        if not state.dead then return end
    end
    info.dead = true
end

function gadget:UnitCreated(_, _, team)
    local info = allyTeamInfos[teamToAllyTeam[team]]
    if info then info.unitCount = info.unitCount + 1 end
end

function gadget:UnitDestroyed(_, _, team)
    local ally = teamToAllyTeam[team]
    if not ally then return end
    local info = allyTeamInfos[ally]
    info.unitCount = info.unitCount - 1
    if info.unitCount == 0 then checkEmpty[ally] = true end
end

gadget.UnitGiven = gadget.UnitCreated
gadget.UnitTaken = gadget.UnitDestroyed
