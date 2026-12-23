function gadget:GetInfo()
  return {
    name      = "Awards",
    desc      = "AwardsAwards",
    author    = "Bluestone",
    date      = "2013-07-06",
    license   = "GPLv2",
    layer     = -1,
    enabled   = true -- loaded by default?
  }
end


if (gadgetHandler:IsSyncedCode()) then

local SpAreTeamsAllied = Spring.AreTeamsAllied

local teamInfo = {}
local coopInfo = {}
local present = {}

local playerListByTeam = {} --does not contain specs

local econUnitDefIDs = { --better to hardcode these since its complicated to pick them out with UnitDef properties
	--Powerplants
	UnitDefNames.aafus.id,
	UnitDefNames.afusionplant.id,
	UnitDefNames.amgeo.id,
	UnitDefNames.armadvsol.id,
	UnitDefNames.armfor.id,
	UnitDefNames.armfus.id,
	UnitDefNames.armgeo.id,
	UnitDefNames.armgmm.id,
	UnitDefNames.armsolar.id,
	UnitDefNames.armtide.id,
	UnitDefNames.armuwfus.id,
	UnitDefNames.armuwfus1.id,
	UnitDefNames.armwin.id,
	UnitDefNames.cafus.id,
	UnitDefNames.cfusionplant.id,
	UnitDefNames.cmgeo.id,
	UnitDefNames.coradvsol.id,
	UnitDefNames.corbhmth.id,
  UnitDefNames.corbhmth1.id,
	UnitDefNames.corfus.id,
	UnitDefNames.corgeo.id,
	UnitDefNames.corsolar.id,
	UnitDefNames.cortide.id,
	UnitDefNames.coruwfus.id,
	UnitDefNames.corwin.id,
	UnitDefNames.crnns.id,
	UnitDefNames.tlladvsolar.id,
	UnitDefNames.tllatidal.id,
	UnitDefNames.tllcoldfus.id,
	UnitDefNames.tllgeo.id,
	UnitDefNames.tllmedfusion.id,
	UnitDefNames.tllmegacoldfus.id,
	UnitDefNames.tllmohogeo.id,
	UnitDefNames.tllsolar.id,
	UnitDefNames.tlltide.id,
	UnitDefNames.tlluwfusion.id,
	UnitDefNames.tllwin.id,
	UnitDefNames.tllwin1.id,
	UnitDefNames.corawin.id,
	UnitDefNames.armawin.id,
	UnitDefNames.coratidal.id,
	UnitDefNames.armatidal.id,
	UnitDefNames.armgen.id,
	UnitDefNames.corgen.id,
	UnitDefNames.tllgen.id,
	UnitDefNames.corgeo_mini.id,
	UnitDefNames.armgeo_mini.id,
	UnitDefNames.tllgeo_mini.id,
	UnitDefNames.armsolar.id,
	UnitDefNames.corsolar.id,
	UnitDefNames.crnns.id,
	UnitDefNames.tllsolar.id,
	UnitDefNames.tlladvsolar.id,
	UnitDefNames.armefus.id,
  UnitDefNames.armufus.id,
	UnitDefNames.corefus.id,
	UnitDefNames.corufus.id,
	UnitDefNames.tllefus.id,
  UnitDefNames.tllufus.id,
  UnitDefNames.tlluwefusion.id,
  UnitDefNames.talon_solar.id,
  UnitDefNames.talon_advsolar.id,
  UnitDefNames.talon_win.id,
  UnitDefNames.talon_win1.id,
	UnitDefNames.talon_gen.id,
	UnitDefNames.talon_ckfus.id,
	UnitDefNames.talon_sfus.id,
	UnitDefNames.talon_afus.id,
	UnitDefNames.talon_efus.id,
	UnitDefNames.talon_uwfus.id,
  UnitDefNames.talon_uwefus.id,
  UnitDefNames.talon_ufus.id,
  UnitDefNames.talon_pyroclastic.id,
  UnitDefNames.gok_solar.id,
  UnitDefNames.gok_advsolar.id,
  UnitDefNames.gok_win.id,
  UnitDefNames.gok_win1.id,
	UnitDefNames.gok_gen.id,
	UnitDefNames.gok_fusion.id,
	UnitDefNames.gok_efusion.id,
	UnitDefNames.gok_sfusion.id,
	UnitDefNames.gok_uwfusion.id,
  UnitDefNames.gok_geo.id,
  UnitDefNames.gok_geo_mini.id,
  UnitDefNames.gok_mohogeo.id,

  UnitDefNames.gok_egeo.id,
  UnitDefNames.talon_egeo.id,
  UnitDefNames.tllegeo.id,

  UnitDefNames.rumad_gen.id,
  UnitDefNames.rumad_fusion.id,
  UnitDefNames.rumad_sfusion.id,
  UnitDefNames.rumad_efusion.id,
  UnitDefNames.rumad_solar.id,
  UnitDefNames.rumad_advsolar.id,
  UnitDefNames.rumad_win.id,
  --UnitDefNames.rumad_gen.id,
  UnitDefNames.rumad_geo_mini.id,
  UnitDefNames.rumad_geo.id,
  UnitDefNames.rumad_mohogeo.id,
  UnitDefNames.rumad_tide.id,
  UnitDefNames.rumad_tide1.id,

	--Metal Makers
	UnitDefNames.armmakr.id,
	UnitDefNames.armfmkr.id,
	UnitDefNames.armamaker.id,
	UnitDefNames.armmmkr.id,
	UnitDefNames.armuwmmm.id,
	UnitDefNames.ametalmakerlvl2.id,
	UnitDefNames.ametalmakerlvl3.id,
	UnitDefNames.ametalmakerlvl4.id,
	UnitDefNames.cormakr.id,
	UnitDefNames.corfmkr.id,
	UnitDefNames.coramaker.id,
	UnitDefNames.cormmkr.id,
	UnitDefNames.coruwmmm.id,
	UnitDefNames.cmetalmakerlvl2.id,
	UnitDefNames.cmetalmakerlvl3.id,
  UnitDefNames.cmetalmakerlvl4.id,
	UnitDefNames.tllmm.id,
	UnitDefNames.tllwmconv.id,
	UnitDefNames.tllammaker.id,
	UnitDefNames.tllwmmohoconv.id,
	UnitDefNames.tllmetalmakerlvl3.id,
  UnitDefNames.tllmetalmakerlvl4.id,
	UnitDefNames.talon_makr.id,
	UnitDefNames.talon_fmkr.id,
	UnitDefNames.talon_makr1.id,
	UnitDefNames.talon_metalmakerlvl2.id,
	UnitDefNames.talon_metalmakerlvl3.id,
  UnitDefNames.talon_metalmakerlvl4.id,
  UnitDefNames.gok_makr.id,
  UnitDefNames.gok_fmkr.id,
  UnitDefNames.gok_makr1.id,
  UnitDefNames.gok_metalmakerlvl2.id,
  UnitDefNames.gok_metalmakerlvl3.id,
  UnitDefNames.gok_metalmakerlvl4.id,
  UnitDefNames.rumad_metalmakerlvl1.id,
  UnitDefNames.rumad_metalmakerlvl2.id,
  UnitDefNames.rumad_metalmakerlvl3.id,
  UnitDefNames.rumad_fmetalmakerlvl1.id,
}


function gadget:Initialize()
    -- helpful for debugging/testing
	local teamList = Spring.GetTeamList()
	for _,teamID in pairs(teamList) do
		local playerList = Spring.GetPlayerList(teamID)
		local list = {} --without specs
		for _,playerID in pairs(playerList) do
			local name, _, isSpec = Spring.GetPlayerInfo(playerID)
			if not isSpec then
				table.insert(list, name)
			end
		end
		playerListByTeam[teamID] = list
	end
end


-----------------------------------
-- set up book keeping
-----------------------------------

function gadget:GameStart()
	--make table of teams eligible for awards
	local allyTeamIDs = Spring.GetAllyTeamList()
	local gaiaTeamID = Spring.GetGaiaTeamID()
	for i=1,#allyTeamIDs do
		local teamIDs = Spring.GetTeamList(allyTeamIDs[i])
		for j=1,#teamIDs do
			local _,_,_,isAiTeam = Spring.GetTeamInfo(teamIDs[j])
			local isLuaAI = (Spring.GetTeamLuaAI(teamIDs[j]) ~= "")
			local isGaiaTeam = (teamIDs[j] == gaiaTeamID)
			if ((not isAiTeam) and (not isLuaAi) and (not isGaiaTeam)) then
				local playerIDs = Spring.GetPlayerList(teamIDs[j])
				local numPlayers = 0
				for _,playerID in pairs(playerIDs) do
					local _,_,isSpec = Spring.GetPlayerInfo(playerID)
					if not isSpec then
						numPlayers = numPlayers + 1
					end
				end

				if numPlayers > 0 then
					present[teamIDs[j]] = true
					teamInfo[teamIDs[j]] = {allDmg=0, ecoDmg=0, fightDmg=0, otherDmg=0, dmgDealt=0, ecoUsed=0, effScore=0, ecoProd=0, lastKill=0, dmgRec=0, sleepTime=0, present=true,}
					coopInfo[teamIDs[j]] = {players=numPlayers,}
				else
					present[teamIDs[j]] = false
				end
			else
				present[teamIDs[j]] = false
			end
		end
	end
end

function isEcon(unitDefID)
	--return true if unitDefID is an eco producer, false otherwise
	for _,id in pairs(econUnitDefIDs) do
		if unitDefID == id then
			return true
		end
	end
	return false
end

-----------------------------------
-- track kill damages (measure by cost of killed unit)
-----------------------------------

function gadget:UnitDestroyed(unitID, unitDefID, teamID, attackerID, attackerDefID, attackerTeamID)
	-- add destroyed unitID cost to stats for attackerTeamID
	if not attackerTeamID then return end
	if attackerTeamID == gaiaTeamID then return end
	if not present[attackerTeamID] then return end
	if (not unitDefID) or (not teamID) then return end
	if SpAreTeamsAllied(teamID, attackerTeamID) then return end

	--keep track of who didn't kill for longest (sleeptimes)
	local curTime = Spring.GetGameSeconds()
	if (curTime - teamInfo[attackerTeamID].lastKill > teamInfo[attackerTeamID].sleepTime) then
		teamInfo[attackerTeamID].sleepTime = curTime - teamInfo[attackerTeamID].lastKill
	end
	teamInfo[attackerTeamID].lastKill = curTime

	local ud = UnitDefs[unitDefID]
	local cost = ud.energyCost + 60 * ud.metalCost

	--keep track of killing
	teamInfo[attackerTeamID].allDmg = teamInfo[attackerTeamID].allDmg + cost
	if #(ud.weapons) > 0 then
		teamInfo[attackerTeamID].fightDmg = teamInfo[attackerTeamID].fightDmg + cost
	elseif isEcon(unitDefID) then
		teamInfo[attackerTeamID].ecoDmg = teamInfo[attackerTeamID].ecoDmg + cost
	else
		teamInfo[attackerTeamID].otherDmg = teamInfo[attackerTeamID].otherDmg + cost --currently not using this but recording it for interest
	end

	--Spring.Echo(teamInfo[attackerTeamID].fightDmg, teamInfo[attackerTeamID].ecoDmg, teamInfo[attackerTeamID].otherDmg)
end

---------------------------------
-- for debugging/testing
--[[
function FindPlayerName(teamID)
    local plList = playerListByTeam[teamID]
	local name
	if plList[1] then
		name = plList[1]
		if #plList > 1 then
			name = name .. " (coop)"
		end
	else
		name = "(unknown)"
	end
	return name
end
local effSampleRate = 15
function gadget:GameFrame(n)
    if n%(30*effSampleRate)~=0 or n==0 then return end
     	local topScore = -1
    local topTeam = 0
    local nDmg = 0
    local nTeams = 0
    for teamID,_ in pairs(teamInfo) do
        local eff = CalculateEfficiency(teamID)
        if eff > topScore then
            topScore = eff
            topTeam = teamID
        end
        nDmg = nDmg + teamInfo[teamID].allDmg
        nTeams = nTeams + 1
    end
    Spring.Echo("> most eff: " .. FindPlayerName(topTeam) .. ", score " .. topScore, "nTeamDmg = " .. nDmg/nTeams)
    if localtestDebug and n==900 then
        Spring.GameOver({1,0})
    end
end
]]

-----------------------------------
-- work out who wins the awards
-----------------------------------

function CalculateEfficiency(teamID)
   	--calculate total damage dealt and unitsDeadCost
	local totalDmg = 1 -- minor hack, avoid div0
    local totalEco = 1
    local nTeams = 0
	for tID,_ in pairs(teamInfo) do
		local cur_max = Spring.GetTeamStatsHistory(tID)
		local stats = Spring.GetTeamStatsHistory(tID, cur_max, cur_max)
		totalDmg = totalDmg + teamInfo[tID].allDmg
		totalEco = totalEco + stats[1].energyUsed + 60 * stats[1].metalUsed -- don't count excessed & reclaimed res
        nTeams = nTeams + 1
    end

    -- calculate efficiency score
    local cur_max = Spring.GetTeamStatsHistory(teamID)
    local stats = Spring.GetTeamStatsHistory(teamID, cur_max, cur_max)
	local teamEco = stats[1].energyProduced + 60 * stats[1].metalProduced -- do count excessed & reclaimed res
    local pEco = (teamEco / totalEco) -- [0,1]
    local pDmg = (teamInfo[teamID].allDmg / totalDmg) -- [0,infty), due to m/e excessed, but typically [0,1]
    local effScore = nTeams * (pDmg - pEco)

    --Spring.Echo("eff: scores " .. effScore, pDmg, pEco, " for " .. FindPlayerName(teamID))
    return effScore
end


function gadget:GameOver(winningAllyTeams)

    --get stuff from engine stats (not all of which is currently used)
	for teamID,_ in pairs(teamInfo) do
		local cur_max = Spring.GetTeamStatsHistory(teamID)
		local stats = Spring.GetTeamStatsHistory(teamID, cur_max, cur_max)
		teamInfo[teamID].ecoUsed = teamInfo[teamID].ecoUsed + stats[1].energyUsed + 60 * stats[1].metalUsed -- might already be non-zero due to accounting in UnitTaken
		teamInfo[teamID].ecoProd = stats[1].energyProduced + 60 * stats[1].metalProduced
		teamInfo[teamID].dmgDealt = stats[1].damageDealt
		teamInfo[teamID].dmgRec = stats[1].damageReceived
	end

	--take account of coop, calculate total damage and nTeams
    local nDmg = 1
    local nTeams = 0
	for teamID,_ in pairs(teamInfo) do
		teamInfo[teamID].allDmg = teamInfo[teamID].allDmg / coopInfo[teamID].players
		teamInfo[teamID].ecoDmg = teamInfo[teamID].ecoDmg / coopInfo[teamID].players
		teamInfo[teamID].fightDmg = teamInfo[teamID].fightDmg / coopInfo[teamID].players
		teamInfo[teamID].otherDmg = teamInfo[teamID].otherDmg / coopInfo[teamID].players
		teamInfo[teamID].dmgRec = teamInfo[teamID].dmgRec / coopInfo[teamID].players

        nDmg = nDmg + teamInfo[teamID].allDmg
        nTeams = nTeams + 1
    end

    -- calculate efficiencies
	for teamID,_ in pairs(teamInfo) do
        local eff = CalculateEfficiency(teamID)
        if nDmg > 7500 * nTeams  then
            teamInfo[teamID].effScore = eff
        else
            teamInfo[teamID].effScore = -1
        end
    end

	--award awards
	local ecoKillAward, ecoKillAwardSec, ecoKillAwardThi, ecoKillScore, ecoKillScoreSec, ecoKillScoreThi = -1,-1,-1,0,0,0
	local fightKillAward, fightKillAwardSec, fightKillAwardThi, fightKillScore, fightKillScoreSec, fightKillScoreThi = -1,-1,-1,0,0,0
	local effKillAward, effKillAwardSec, effKillAwardThi, effKillScore, effKillScoreSec, effKillScoreThi = -1,-1,-1,0,0,0
	local ecoAward, ecoScore = -1,0
	local dmgRecAward, dmgRecScore = -1,0
	local sleepAward, sleepScore = -1,0
	for teamID,_ in pairs(teamInfo) do
		--deal with sleep times
		local curTime = Spring.GetGameSeconds()
		if (curTime - teamInfo[teamID].lastKill > teamInfo[teamID].sleepTime) then
			teamInfo[teamID].sleepTime = curTime - teamInfo[teamID].lastKill
		end
		--eco killing award
		if ecoKillScore < teamInfo[teamID].ecoDmg then
			ecoKillScoreThi = ecoKillScoreSec
			ecoKillAwardThi = ecoKillAwardSec
			ecoKillScoreSec = ecoKillScore
			ecoKillAwardSec = ecoKillAward
			ecoKillScore = teamInfo[teamID].ecoDmg
			ecoKillAward = teamID
		elseif ecoKillScoreSec < teamInfo[teamID].ecoDmg then
			ecoKillScoreThi = ecoKillScoreSec
			ecoKillAwardThi = ecoKillAwardSec
			ecoKillScoreSec = teamInfo[teamID].ecoDmg
			ecoKillAwardSec = teamID
		elseif ecoKillScoreThi < teamInfo[teamID].ecoDmg then
			ecoKillScoreThi = teamInfo[teamID].ecoDmg
			ecoKillAwardThi = teamID
		end
		--fight killing award
		if fightKillScore < teamInfo[teamID].fightDmg then
			fightKillScoreThi = fightKillScoreSec
			fightKillAwardThi = fightKillAwardSec
			fightKillScoreSec = fightKillScore
			fightKillAwardSec = fightKillAward
			fightKillScore = teamInfo[teamID].fightDmg
			fightKillAward = teamID
		elseif fightKillScoreSec < teamInfo[teamID].fightDmg then
			fightKillScoreThi = fightKillScoreSec
			fightKillAwardThi = fightKillAwardSec
			fightKillScoreSec = teamInfo[teamID].fightDmg
			fightKillAwardSec = teamID
		elseif fightKillScoreThi < teamInfo[teamID].fightDmg then
			fightKillScoreThi = teamInfo[teamID].fightDmg
			fightKillAwardThi = teamID
		end
		--efficiency ratio award
		if effKillScore < teamInfo[teamID].effScore then
			effKillScoreThi = effKillScoreSec
			effKillAwardThi = effKillAwardSec
			effKillScoreSec = effKillScore
			effKillAwardSec = effKillAward
			effKillScore = teamInfo[teamID].effScore
			effKillAward = teamID
		elseif effKillScoreSec < teamInfo[teamID].effScore then
			effKillScoreThi = effKillScoreSec
			effKillAwardThi = effKillAwardSec
			effKillScoreSec = teamInfo[teamID].effScore
			effKillAwardSec = teamID
		elseif effKillScoreThi < teamInfo[teamID].effScore then
			effKillScoreThi = teamInfo[teamID].effScore
			effKillAwardThi = teamID
		end

		--eco prod award
		if ecoScore < teamInfo[teamID].ecoProd then
			ecoScore = teamInfo[teamID].ecoProd
			ecoAward = teamID
		end
		--most damage rec award
		if dmgRecScore < teamInfo[teamID].dmgRec then
			dmgRecScore = teamInfo[teamID].dmgRec
			dmgRecAward = teamID
		end
		--longest sleeper award
		if sleepScore < teamInfo[teamID].sleepTime and teamInfo[teamID].sleepTime > 12*60 then
			sleepScore = teamInfo[teamID].sleepTime
			sleepAward = teamID
		end
	end

	--is the cow awarded?
	local cowAward = -1
	if ecoKillAward ~= -1 and (ecoKillAward == fightKillAward) and (fightKillAward == effKillAward) and ecoKillAward ~= -1 then --check if some team got all the awards
		if winningAllyTeams and winningAllyTeams[1] then
			local won = false
			local _,_,_,_,_,cowAllyTeamID = Spring.GetTeamInfo(ecoKillAward)
			for _,allyTeamID in pairs(winningAllyTeams) do
				if cowAllyTeamID == allyTeamID then --check if this team won the game
					cowAward = ecoKillAward
					break
				end
			end
		end
	end

	--tell unsynced
	SendToUnsynced("ReceiveAwards", ecoKillAward, ecoKillAwardSec, ecoKillAwardThi, ecoKillScore, ecoKillScoreSec, ecoKillScoreThi,
									fightKillAward, fightKillAwardSec, fightKillAwardThi, fightKillScore, fightKillScoreSec, fightKillScoreThi,
									effKillAward, effKillAwardSec, effKillAwardThi, effKillScore, effKillScoreSec, effKillScoreThi,
									ecoAward, ecoScore,
									dmgRecAward, dmgRecScore,
									sleepAward, sleepScore,
									cowAward)

end



-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------
else  -- UNSYNCED
-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

local function ProcessAwards(_,ecoKillAward, ecoKillAwardSec, ecoKillAwardThi, ecoKillScore, ecoKillScoreSec, ecoKillScoreThi,
						fightKillAward, fightKillAwardSec, fightKillAwardThi, fightKillScore, fightKillScoreSec, fightKillScoreThi,
						effKillAward, effKillAwardSec, effKillAwardThi, effKillScore, effKillScoreSec, effKillScoreThi,
						ecoAward, ecoScore,
						dmgRecAward, dmgRecScore,
						sleepAward, sleepScore,
						cowAward)

    --record who won which awards in chat message (for demo parsing by replays.springrts.com)
	--make all values positive, as unsigned ints are easier to parse
	local ecoKillLine    = '\161' .. tostring(1+ecoKillAward) .. ':' .. tostring(ecoKillScore) .. '\161' .. tostring(1+ecoKillAwardSec) .. ':' .. tostring(ecoKillScoreSec) .. '\161' .. tostring(1+ecoKillAwardThi) .. ':' .. tostring(ecoKillScoreThi)
	local fightKillLine  = '\162' .. tostring(1+fightKillAward) .. ':' .. tostring(fightKillScore) .. '\162' .. tostring(1+fightKillAwardSec) .. ':' .. tostring(fightKillScoreSec) .. '\162' .. tostring(1+fightKillAwardThi) .. ':' .. tostring(fightKillScoreThi)
	local effKillLine    = '\163' .. tostring(1+effKillAward) ..  ':' .. tostring(effKillScore) .. '\163' .. tostring(1+effKillAwardSec) .. ':' .. tostring(effKillScoreSec) .. '\163' .. tostring(1+effKillAwardThi) .. ':' .. tostring(effKillScoreThi)
	local otherLine      = '\164' .. tostring(1+cowAward) .. '\165' ..  tostring(1+ecoAward) .. ':' .. tostring(ecoScore).. '\166' .. tostring(1+dmgRecAward) .. ':' .. tostring(dmgRecScore) ..'\167' .. tostring(1+sleepAward) .. ':' .. tostring(sleepScore)
	local awardsMsg = ecoKillLine .. fightKillLine .. effKillLine .. otherLine
	Spring.SendLuaRulesMsg(awardsMsg)

	-- Keep the replay protocol independent of whether the results UI is enabled.
	if Script.LuaUI("MatchAwards") then
		Script.LuaUI.MatchAwards({
			economy = {{ecoKillAward, ecoKillScore}, {ecoKillAwardSec, ecoKillScoreSec}, {ecoKillAwardThi, ecoKillScoreThi}},
			combat = {{fightKillAward, fightKillScore}, {fightKillAwardSec, fightKillScoreSec}, {fightKillAwardThi, fightKillScoreThi}},
			efficiency = {{effKillAward, effKillScore}, {effKillAwardSec, effKillScoreSec}, {effKillAwardThi, effKillScoreThi}},
			production = {ecoAward, ecoScore},
			damage = {dmgRecAward, dmgRecScore},
			sleep = {sleepAward, sleepScore},
			cow = cowAward,
		})
	end
end

function gadget:Initialize()
	gadgetHandler:AddSyncAction("ReceiveAwards", ProcessAwards)
end

function gadget:Shutdown()
	gadgetHandler:RemoveSyncAction("ReceiveAwards")
end

end
