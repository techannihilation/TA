--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  Copyright (C) 2008.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------



function widget:GetInfo()
	return {
		name      = "AdvPlayersList",
		desc      = "Player list, resource sharing and team status.",
		author    = "Marmoth. (spiced up by Floris)",
		date      = "25 april 2015",
		version   = "21.0",
		license   = "GNU GPL, v2 or later",
		layer     = -5,
		enabled   = true,  --  loaded by default?
	}
end

--Changelog
-- before v8.0 developed outside of BA by Marmoth
-- v9.0 (Bluestone): modifications to deal with twice as many players/specs; specs are rendered in a small font and cpu/ping does not show for them. 
-- v9.1 ([teh]decay): added notification about shared resources
-- v10  (Bluestone): Better use of opengl for a big speed increase & less spaghetti
-- v11  (Bluestone): Get take info from cmd_idle_players
-- v11.1 (Bluestone): Added TrueSkill column
-- v11.2 (Bluestone): Remove lots of hardcoded crap about module names/pictures
-- v11.3 (Bluestone): More cleaning up
-- v11.4 (Bluestone): Mute people with ctrl+click on their name
-- v12   (Floris): Restyled looks + added imageDirectory var + HD-ified rank and some other icons
-- v13   (Floris): Added scale buttons. Added grey cpu/ping icons for spectators. Resized elements. Textured bg. Spec label click to unfold/fold. Added guishader. Lockcamera on doubleclick. Ping in ms/sec/min. Shows dot icon in front of tracked player. HD-ified lots of other icons. Speccing/dead player keep their color. Improved e/m share gui responsiveness. + removed the m_spec option
-- v14   (Floris): Added country flags + Added camera icons for locked camera + specs show bright when they are broadcasting new lockcamera positions + bugfixed lockcamera for specs. Auto scales with resolution changes.
-- v15   (Floris): Integrated LockCamers widget code
-- v16	 (Floris): Added chips next to gambling-spectators for betting system
-- v17	 (Floris): Added alliances display and button and /cputext option
-- v18	 (Floris): Player system shown on tooltip + added FPS counter + replaced allycursor data with activity gadget data (all these features need gadgets too)
-- v19   (Floris): added player resource bars
-- v20   (Floris): added /alwayshidespecs + fixed drawing when playerlist is at the leftside of the screen
-- v21   (Floris): added toggle LoS and /specfullview when camera tracking a player

--------------------------------------------------------------------------------
-- Widget Scale
--------------------------------------------------------------------------------

local customScale			= 1
local pointDuration    		= 40
local cpuText				= false
local drawAlliesLabel = false
local alwaysHideSpecs = false
local lockcameraHideEnemies = false --true
local lockcameraLos = false --true

--------------------------------------------------------------------------------
-- SPEED UPS
--------------------------------------------------------------------------------

local Spring_GetGameSeconds      = Spring.GetGameSeconds
local Spring_GetGameFrame	    	 = Spring.GetGameFrame
local Spring_GetAllyTeamList     = Spring.GetAllyTeamList
local Spring_GetTeamInfo         = Spring.GetTeamInfo
local Spring_GetTeamList         = Spring.GetTeamList
local Spring_GetPlayerInfo       = Spring.GetPlayerInfo
local Spring_GetPlayerList       = Spring.GetPlayerList
local Spring_GetTeamColor        = Spring.GetTeamColor
local Spring_GetLocalAllyTeamID  = Spring.GetLocalAllyTeamID
local Spring_GetLocalTeamID      = Spring.GetLocalTeamID
local Spring_GetLocalPlayerID    = Spring.GetLocalPlayerID
local Spring_ShareResources      = Spring.ShareResources
local Spring_GetTeamUnitCount    = Spring.GetTeamUnitCount
local Echo                       = Spring.Echo
local Spring_GetTeamResources    = Spring.GetTeamResources
local Spring_SendCommands        = Spring.SendCommands
local Spring_GetConfigInt        = Spring.GetConfigInt
local Spring_GetMouseState       = Spring.GetMouseState
local Spring_GetAIInfo           = Spring.GetAIInfo
local Spring_GetTeamRulesParam   = Spring.GetTeamRulesParam
local Spring_IsGUIHidden		 = Spring.IsGUIHidden
local Spring_GetTeamColor		 = Spring.GetTeamColor
local Spring_GetMyTeamID		 = Spring.GetMyTeamID
local Spring_AreTeamsAllied		 = Spring.AreTeamsAllied

local GetCameraState = Spring.GetCameraState
local SetCameraState = Spring.SetCameraState
local GetCameraNames = Spring.GetCameraNames

local gl_Texture          = gl.Texture
local gl_Rect             = gl.Rect
local gl_TexRect          = gl.TexRect
local gl_Color            = gl.Color
local gl_CreateList	      = gl.CreateList
local gl_BeginEnd         = gl.BeginEnd
local gl_DeleteList	      = gl.DeleteList
local gl_CallList         = gl.CallList
local MainList, Background
local roster = { dirty = true }
local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local gl_Text = ui.Text
local gl_GetTextWidth	  = gl.GetTextWidth
local gl_GetTextHeight  = gl.GetTextHeight

--------------------------------------------------------------------------------
-- IMAGES
--------------------------------------------------------------------------------

local imageDirectory  = ":n:LuaUI/Images/advplayerslist/"

local flagsDirectory  = imageDirectory.."flags/"

local bgcorner        = "LuaUI/Images/bgcorner.png"

local pics = {
	chipPic         = imageDirectory.."chip.dds",
	currentPic      = imageDirectory.."indicator.dds",
	unitsPic        = imageDirectory.."units.dds",
	energyPic       = imageDirectory.."energy.dds",
	metalPic        = imageDirectory.."metal.dds",
	notFirstPic     = imageDirectory.."notfirst.dds",
	notFirstPicWO   = imageDirectory.."notfirstwo.png",
	pingPic         = imageDirectory.."ping.dds",
	cpuPic          = imageDirectory.."cpu.dds",
	selectPic       = imageDirectory.."select.png",
	barPic          = imageDirectory.."bar.png",
	pointPic        = imageDirectory.."point.dds",
	lowPic          = imageDirectory.."low.dds",
	arrowPic        = imageDirectory.."arrow.dds",
	takePic         = imageDirectory.."take.dds",
	takebPic        = imageDirectory.."takeb.png",
	cameraPic       = imageDirectory.."camera.dds",
	readyTexture    = imageDirectory.."indicator.dds",
	drawPic         = imageDirectory.."draw.dds",
	allyPic         = imageDirectory.."ally.dds",
	specPic         = imageDirectory.."spec.png",
	chatPic         = imageDirectory.."chat.dds",
	
	rank0      = imageDirectory.."ranks/rank0.dds",
	rank1      = imageDirectory.."ranks/rank1.dds",
	rank2      = imageDirectory.."ranks/rank2.dds",
	rank3      = imageDirectory.."ranks/rank3.dds",
	rank4      = imageDirectory.."ranks/rank4.dds",
	rank5      = imageDirectory.."ranks/rank5.dds",
	rank6      = imageDirectory.."ranks/rank6.dds",
	rank7      = imageDirectory.."ranks/rank7.dds",
	rank8      = imageDirectory.."ranks/rank_unknown.dds",
}

local sidePics        = {}  -- loaded in SetSidePics function
local originalColourNames = {} -- loaded in SetOriginalColourNames, format is originalColourNames['name'] = colourString

--------------------------------------------------------------------------------
-- Colors
--------------------------------------------------------------------------------

local pingCpuColors   = {
	[1] = {r = 0.11, g = 0.82, b = 0.11},
	[2] = {r = 0.4, g = 0.75, b = 0.2},
	[3] = {r = 0.72, g = 0.72, b = 0.2},
	[4] = {r = 0.82, g = 0.27, b = 0.18},
	[5] = {r = 1, g = 0.15, b = 0.3}
}

--------------------------------------------------------------------------------
-- Time Variables
--------------------------------------------------------------------------------

local blink           = true
local lastTime        = 0
local blinkTime       = 0
local now             = 0

--------------------------------------------------------------------------------
-- LockCamera variables
--------------------------------------------------------------------------------

local transitionTime	= 1 --how long it takes the camera to move when trackign a player
local listTime			= 14 --how long back to look for recent broadcasters

local myPlayerID = Spring.GetMyPlayerID()
local lockPlayerID

local lastBroadcasts = {}
local recentBroadcasters = {}
local newBroadcaster = false
local totalTime = 0
local playerScores = {}

local aliveAllyTeams = {}

local myLastCameraState


--------------------------------------------------------------------------------
-- 
--------------------------------------------------------------------------------

local playSounds = true
local buttonclick = 'LuaUI/Sounds/buildbar_waypoint.wav'
local sliderdrag = 'LuaUI/Sounds/buildbar_rem.wav'

local lastActivity = {}
local lastFpsData = {}
local lastSystemData = {}
local lastGpuMemData = {}

--------------------------------------------------------------------------------
-- Tooltip
--------------------------------------------------------------------------------

local tipText, tip = nil, {}

--------------------------------------------------------------------------------
-- Players counts and info
--------------------------------------------------------------------------------

-- local player info
local myAllyTeamID
local myTeamID
local mySpecStatus,fullView,_ = Spring.GetSpectatingState()

--General players/spectator count and tables
local player = {}
local playerSpecs = {}
local playerReadyState = {}
local numberOfSpecs = 0

-- Use the same insignia as the faction picker. Resolve the commander
-- and lobby side once, outside the roster drawing and update loops.
local factionIcons = {}
for _, side in ipairs(Spring.GetSideData()) do
	local path = "LuaUI/Images/" .. side.sideName .. ".png"
	local commander = UnitDefNames[side.startUnit]
	factionIcons[side.sideName] = path
	if commander then factionIcons[commander.id] = path end
end

--Name for absent/resigned players
local absentName = " --- "

--Did the game start yet?
local gameStarted = false
--------------------------------------------------------------------------------
-- Button check variable
--------------------------------------------------------------------------------


local shareDrag, unitClickTeam, unitClickTime
local sliderTravel = 39

local dblclickPeriod = 0.4
local backgroundMargin = 7
local widgetRelRight = 0

--------------------------------------------------------------------------------
-- GEOMETRY VARIABLES
--------------------------------------------------------------------------------

local vsx,vsy  			= gl.GetViewSizes()

local openClose     	= 0
local widgetTop     	= 0
local widgetRight   	= 1
local widgetHeight  	= 0
local widgetWidth   	= 0
local widgetPosX    	= vsx-200
local widgetPosY    	= 0
local widgetScale		= 1

local expandDown    	= false
local expandLeft    	= true
local right

local activePlayers  	= {}
local labelOffset    	= 18
local separatorOffset	= 4
local playerOffset   	= 17
local specOffset 	 	= 12
local drawList       	= {}
local drawListOffset 	= {}
local backgroundDirty = true
local mainListDirty = true
local HasActiveMainListEffects
local teamN	
local prevClickTime = -1
local specListShow = true

--------------------------------------------------
-- Modules
--------------------------------------------------


local m_indent, m_rank, m_side, m_ID, m_name, m_share, m_chat, m_cpuping
local position = 1
m_indent = {
	name	  = "indent",
	spec      = true, --display for specs?
	play      = true, --display for players?
	active    = true, --display? (overrides above)
	default   = true, --display by default?
	width     = 2,
	position  = position,
	posX      = 0,
}
position = position + 1

m_ID = {
	name	  = "id",
	spec      = true,
	play      = true,
	active    = false,
	width     = 14,
	position  = position,
	posX      = 0,
}
position = position + 1

m_rank = {
	name	  = "rank",
	spec      = true, --display for specs?
	play      = true, --display for players?
	active    = true, --display? (overrides above)
	default   = false, --display by default?
	width     = 16,
	position  = position,
	posX      = 0,
}
position = position + 1

m_country = {
	name	  = "country",
	spec      = true,
	play      = true,
	active    = true,
	default   = true,
	width     = 16,
	position  = position,
	posX      = 0,
}
position = position + 1

m_side = {
	name	  = "side",
	spec      = true,
	play      = true,
	active    = false,
	width     = 18,
	position  = position,
	posX      = 0,
}
position = position + 1

m_skill = {
	name	  = "skill",
	spec      = true,
	play      = true,
	active    = true,
	width     = 16,
	position  = position,
	posX      = 0,
}
position = position + 1

m_name = {
	name      = "name",
	spec      = true,
	play      = true,
	active    = true,
	width     = 10,
	position  = position,
	posX      = 0,
}
position = position + 1

m_cpuping = {
	name 	  = "cpuping",
	spec      = true,
	play      = true,
	active    = true,
	width     = 31,
	position  = position,
	posX      = 0,
}
position = position + 1

m_resources = {
	name 	    = "resources",
	spec      = true,
	play      = true,
	active    = true,
	width     = 24,
	position  = position,
	posX      = 0,
}
position = position + 1

m_share = {
	name 	  = "share",
	spec      = false,
	play      = true,
	active    = true,
	width     = 50,
	position  = position,
	posX      = 0,
}
position = position + 1

m_chat = {
	name	  = "chat",
	spec      = false,
	play      = true,
    active    = false,
	width     = 18,
	position  = position,
	posX      = 0,
}
position = position + 1

local fixedallies = tonumber(Spring.GetModOptions().fixedallies)
local drawAllyButton = false --(not fixedallies or fixedallies == 0)
m_alliance = {
	name 	  = "ally",
	spec      = false,
	play      = true,
	active    = true,
	width     = 16,
	position  = position,
	posX      = 0,
}
if not drawAllyButton then
	m_alliance.width = 0
end

local modules = {
	m_indent,
	m_rank,
	m_country,
	m_ID,
	m_side,
	m_name,
	m_skill,
	m_resources,
	m_cpuping,
	m_alliance,
	m_share,
	m_chat,
}

local m_point = {
	active = true,
	defaut = true,			-- defaults dont seem to be accesible on widget data load
}

local m_take = {
	active = true,
	default = true,
}

local m_seespec = {
	active = true,
	default = true,
}


local specsLabelOffset = 0
local teamsizeVersusText = ""

---------------------------------------------------------------------------------------------------
--  Geometry
---------------------------------------------------------------------------------------------------

-- Reserve space for the unit counter on the local team's rows only.
-- Measure visible players (including AIs) when the roster changes, never per frame.
local countWidth, statSize = 42, 12
local function showUnitCount(data)
	return gameStarted and not mySpecStatus and data.team == myTeamID
end

table.sort(modules, function(a, b) return a.position < b.position end)

local function SetModulesPositionX()
	local nameWidth = 56
	local hasCountry, hasRank, hasSkill = false, false, false
	for _, id in ipairs(drawList) do
		local data = player[id]
		if data then
			if data.spec then
				nameWidth = math.max(nameWidth, ui.Width(data.name, 11) + 8)
			else
				hasCountry = hasCountry or (data.country and data.country ~= "" and data.country ~= "??")
				hasRank = hasRank or (data.rank and data.rank >= 0 and data.rank <= 7)
				hasSkill = hasSkill or (data.skill and data.skill ~= "")
				local extra = showUnitCount(data) and countWidth + 4 or 0
				if not gameStarted and not m_side.active then extra = extra + 16 end
				nameWidth = math.max(nameWidth, ui.Width(data.name, 15) + 8 + extra)
			end
		end
	end

	-- Keep the user's column preferences, but collapse missing lobby data.
	m_country.visible = m_country.active and hasCountry
	m_rank.visible = m_rank.active and hasRank
	m_skill.visible = m_skill.active and hasSkill
	m_indent.width = mySpecStatus and 9 or 2
	local width = 2
	for _, module in ipairs(modules) do
		local enabled = module.active and ((mySpecStatus and module.spec) or (not mySpecStatus and module.play))
		if module == m_country or module == m_rank or module == m_skill then enabled = module.visible end
		module.span = enabled and module.width or 0
		if module ~= m_name then width = width + module.span end
	end
	-- Keep room for the status strip even when optional columns are disabled.
	-- Fit unusually long names in DrawName.
	local minimum = mySpecStatus and 160 or 208
	m_name.width = math.max(minimum - width, math.min(146, math.ceil(nameWidth)))
	m_name.span = m_name.width
	widgetWidth = width + m_name.width
	local x = 1
	for _, module in ipairs(modules) do
		module.posX = x
		x = x + module.span
	end
	if expandLeft then widgetPosX = vsx - widgetWidth * widgetScale - widgetRelRight end
end

local function ClampWidgetToView()
	local margin = backgroundMargin * widgetScale
	local scaledWidth = widgetWidth * widgetScale
	local scaledHeight = widgetHeight * widgetScale

	if scaledWidth > vsx - (margin * 2) then
		widgetPosX = margin
	elseif widgetPosX + scaledWidth > vsx - margin then
		widgetPosX = vsx - scaledWidth - margin
		expandLeft = true
	elseif widgetPosX < margin then
		widgetPosX = margin
		expandLeft = false
	end

	if scaledHeight > vsy - (margin * 2) then
		widgetPosY = margin
	elseif widgetPosY + scaledHeight > vsy - margin then
		widgetPosY = vsy - scaledHeight - margin
		expandDown = true
	elseif widgetPosY < margin then
		widgetPosY = margin
		expandDown = false
	end

	widgetTop = widgetPosY + scaledHeight
	widgetRight = widgetPosX + widgetWidth
	widgetRelRight = vsx - (widgetPosX + scaledWidth)
	right = widgetPosX + (scaledWidth / 2) > vsx / 2
end

local function UpdateAlliances()
	playerList = Spring_GetPlayerList()
	teamList = Spring_GetTeamList()
	for _,playerID in pairs (playerList) do
		if not player[playerID].spec then
			local alliances = {}
			for _,player2ID in pairs (playerList) do
				if not player[playerID].spec and not player[player2ID].spec and playerID ~= player2ID  and  player[playerID].team ~= nil and player[player2ID].team ~= nil and  player[playerID].allyteam ~= player[player2ID].allyteam  and  Spring_AreTeamsAllied(player[player2ID].team, player[playerID].team) then
					table.insert(alliances, player2ID)
				end
			end
			player[playerID].alliances = alliances
		end
	end
end


---------------------------------------------------------------------------------------------------
--  LockCamera stuff
---------------------------------------------------------------------------------------------------

local function UpdateRecentBroadcasters()
	recentBroadcasters = {}
	local i = 1
	for playerID, info in pairs(lastBroadcasts) do
		lastTime = info[1]
		if (totalTime - lastTime <= listTime or playerID == lockPlayerID) then
			if (totalTime - lastTime <= listTime) then
				recentBroadcasters[playerID] = totalTime - lastTime
			end
			i = i + 1
		end
	end
end

local function LockCamera(playerID)
	if playerID and playerID ~= myPlayerID and playerID ~= lockPlayerID then
		if lockcameraHideEnemies and not select(3,Spring_GetPlayerInfo(playerID)) then
			if not fullView then
				sceduledSpecFullView = 1
				Spring.SendCommands("specfullview")
			else
				sceduledSpecFullView = 2
				Spring.SendCommands("specfullview")
			end
			if lockcameraLos and mySpecStatus and Spring.GetMapDrawMode()~="los" then
				Spring.SendCommands("togglelos")
			end
		elseif lockcameraHideEnemies and select(3,Spring_GetPlayerInfo(playerID)) then
			if not fullView then
				Spring.SendCommands("specfullview")
			end
		end
		lockPlayerID = playerID
		myLastCameraState = myLastCameraState or GetCameraState()
		local info = lastBroadcasts[lockPlayerID]
		if info then
			SetCameraState(info[2], transitionTime)
		end
	else
		if myLastCameraState then
			SetCameraState(myLastCameraState, transitionTime)
			myLastCameraState = nil
		end
		if lockcameraHideEnemies and lockPlayerID and not select(3,Spring_GetPlayerInfo(lockPlayerID)) then
			if not fullView then
				Spring.SendCommands("specfullview")
			end
			if lockcameraLos and mySpecStatus and Spring.GetMapDrawMode()=="los" then
				Spring.SendCommands("togglelos")
			end
		end
		lockPlayerID = nil
	end
	UpdateRecentBroadcasters()
end

function GpuMemEvent(playerID, percentage)
	lastGpuMemData[playerID] = percentage
end

function FpsEvent(playerID, fps)
  lastFpsData[playerID] = fps
end
	
function SystemEvent(playerID, system)
  -- dont trust the recieved data, limiting abuse
  local lines, length = 0, 0
  local function helper(line) lines=lines+1; if string.len(line) then length = string.len(line) end return "" end
	helper((system:gsub("(.-)\r?\n", helper)))
  if lines <= 9 and length <= 64 then
  	lastSystemData[playerID] = system
  end
end

function ActivityEvent(playerID)
  lastActivity[playerID] = os.clock()
	mainListDirty = true
end

function CameraBroadcastEvent(playerID,cameraState)

	--if cameraState is empty then transmission has stopped
	if not cameraState then
		if lastBroadcasts[playerID] then
			lastBroadcasts[playerID] = nil
			newBroadcaster = true
			mainListDirty = true
		end
		if lockPlayerID == playerID then
			LockCamera()
		end
		return
	end
	
	if not lastBroadcasts[playerID] and not newBroadcaster then
		newBroadcaster = true
		mainListDirty = true
	end
	
	lastBroadcasts[playerID] = {totalTime, cameraState}
	mainListDirty = true
	
	if playerID == lockPlayerID then
		SetCameraState(cameraState, transitionTime)
	end
end

---------------------------------------------------------------------------------------------------
--  Init/GameStart (creating players)
---------------------------------------------------------------------------------------------------

function RecvPlayerScores(newPlayerScores)
	playerScores = newPlayerScores or {}
end

function widget:Initialize()
    if not WG["background_opacity_custom"] then
        WG["background_opacity_custom"] = {0,0,0,0.5}
    end

	widgetHandler:RegisterGlobal('getPlayerScoresAdvplayerslist', RecvPlayerScores)
	widgetHandler:RegisterGlobal('CameraBroadcastEvent', CameraBroadcastEvent)
 	widgetHandler:RegisterGlobal('ActivityEvent', ActivityEvent)
 	widgetHandler:RegisterGlobal('FpsEvent', FpsEvent)
 	widgetHandler:RegisterGlobal('GpuMemEvent', GpuMemEvent)
	widgetHandler:RegisterGlobal('SystemEvent', SystemEvent)
	UpdateRecentBroadcasters()
	
	mySpecStatus,fullView,_ = Spring.GetSpectatingState()
	if Spring.GetGameFrame() <= 0 then
		if mySpecStatus and not alwaysHideSpecs then
			specListShow = true
		else
			specListShow = false
		end
	end
	if (Spring.GetConfigInt("ShowPlayerInfo")==1) then
		Spring.SendCommands("info 0")
	end
    
    if Spring.GetGameFrame()>0 then 
        gameStarted = true 
 	end 

	updateWidgetScale()
	SetSidePics() 
	InitializePlayers()
	SortList()
	
	WG['advplayerlist_api'] = {}
	WG['advplayerlist_api'].GetPosition = function()
		local margin = backgroundMargin
	
		local BLcornerX = widgetPosX - margin
		local BLcornerY = widgetPosY - margin
		local TRcornerX = widgetPosX + widgetWidth + margin
		local TRcornerY = widgetPosY + widgetHeight - 1 + margin
		
		local leftPos		= BLcornerX - ((widgetPosX - BLcornerX) * (widgetScale-1))
		local bottomPos		= BLcornerY - ((widgetPosY - BLcornerY) * (widgetScale-1))
		local rightPos		= TRcornerX - ((widgetPosX - TRcornerX) * (widgetScale-1))
		local topPos		= TRcornerY - ((widgetPosY - TRcornerY) * (widgetScale-1))
		
		return {topPos,leftPos,bottomPos,rightPos,widgetScale,right}
	end
    WG['advplayerlist_api'].GetLockPlayerID = function()
        return lockPlayerID
    end
    WG['advplayerlist_api'].SetLockPlayerID = function(playerID)
		LockCamera(playerID)
	end
	WG['advplayerlist_api'].GetLockHideEnemies = function()
		return lockcameraHideEnemies
	end
	WG['advplayerlist_api'].SetLockHideEnemies = function(value)
		lockcameraHideEnemies = value
		if lockPlayerID and not select(3,Spring_GetPlayerInfo(lockPlayerID)) then
			if not lockcameraHideEnemies then
				if not fullView then
					Spring.SendCommands("specfullview")
					if lockcameraLos and mySpecStatus and Spring.GetMapDrawMode()=="los" then
						Spring.SendCommands("togglelos")
					end
				end
			else
				if fullView then
					Spring.SendCommands("specfullview")
					if lockcameraLos and mySpecStatus and Spring.GetMapDrawMode()~="los" then
						Spring.SendCommands("togglelos")
					end
				end
			end
		end
	end
	WG['advplayerlist_api'].GetLockLos = function()
		return lockcameraLos
	end
	WG['advplayerlist_api'].SetLockLos = function(value)
		lockcameraLos = value
		if lockcameraHideEnemies and mySpecStatus and lockPlayerID and not select(3,Spring_GetPlayerInfo(lockPlayerID)) then
			if lockcameraLos and Spring.GetMapDrawMode()~="los" then
				Spring.SendCommands("togglelos")
			elseif not lockcameraLos and Spring.GetMapDrawMode()=="los" then
				Spring.SendCommands("togglelos")
			end
		end
	end
end

function widget:GameFrame(n)
	if n > 0 and not gameStarted then
		if mySpecStatus and not alwaysHideSpecs then
			specListShow = true
		else
			specListShow = false
		end

		gameStarted = true
		SetSidePics()
		InitializePlayers()
		SetOriginalColourNames()
		SortList()
	end
end


function widget:Shutdown()
	ui.Release(roster)
	ui.Release(tip)
	if (WG['guishader_api'] ~= nil) then
		WG['guishader_api'].RemoveRect('advplayerlist')
	end
	WG['advplayerlist_api'] = nil
	widgetHandler:DeregisterGlobal('CameraBroadcastEvent')
	widgetHandler:DeregisterGlobal('ActivityEvent')
	widgetHandler:DeregisterGlobal('FpsEvent')
	widgetHandler:DeregisterGlobal('GpuMemEvent')
	widgetHandler:DeregisterGlobal('SystemEvent')
	if MainList then
		gl_DeleteList(MainList)
	end
	if Background then
		gl_DeleteList(Background)
	end
	if lockPlayerID and mySpecStatus and Spring.GetMapDrawMode()=="los" then
		Spring.SendCommands("togglelos")
	end
end


function SetSidePics()
	for _, playerID in ipairs(Spring_GetPlayerList()) do
		playerReadyState[playerID] = Spring.GetGameRulesParam("player_" .. playerID .. "_readyState")
	end

	for _, team in ipairs(Spring_GetTeamList()) do
		local start = Spring_GetTeamRulesParam(team, "startUnit")
		local icon = factionIcons[start]
		if not icon then
			local _, _, _, _, side = Spring_GetTeamInfo(team, false)
			icon = side and factionIcons[side:lower()] or imageDirectory.."default.png"
		end
		if sidePics[team] ~= icon then
			gl.TextureInfo(icon)
			sidePics[team] = icon
		end
	end
end

function InitializePlayers()
	myPlayerID = Spring_GetLocalPlayerID()
	myTeamID = Spring_GetLocalTeamID()
	myAllyTeamID = Spring_GetLocalAllyTeamID()
	for i = 0, 128 do
		player[i] = {} 
	end
	GetAllPlayers()
end

function GetAllPlayers()
	local noplayer
	local allteams   = Spring_GetTeamList()
	teamN = table.maxn(allteams) - 1               --remove gaia
	for i = 0,teamN-1 do
		local teamPlayers = Spring_GetPlayerList(i, true)
		player[i + 64] = CreatePlayerFromTeam(i)
		for _,playerID in ipairs(teamPlayers) do
			player[playerID] = CreatePlayer(playerID)
		end
		playerSpecs[i] = true		-- (this isnt correct when team consists of only AI)
	end
	for _, playerID in ipairs(Spring_GetPlayerList(-1, true)) do
		local _, active, spec = Spring_GetPlayerInfo(playerID)
		if active and spec then player[playerID] = CreatePlayer(playerID) end
	end
end


function GetAliveAllyTeams()
	aliveAllyTeams = {}
	local allteams   = Spring_GetTeamList()
	teamN = table.maxn(allteams) - 1               --remove gaia
	for i = 0,teamN-1 do
		local _,_, isDead, _, _, tallyteam = Spring_GetTeamInfo(i)
		if not isDead then
			aliveAllyTeams[tallyteam] = true
		end
	end
end


function round(num, idp)
  local mult = 10^(idp or 0)
  return math.floor(num * mult + 0.5) / mult
end

function GetSkill(playerID)
	local customtable = select(11,Spring_GetPlayerInfo(playerID)) or {}
	local tsMu = customtable.skill
	local tsSigma = customtable.skilluncertainty
	local tskill = ""
	if tsMu then
		tskill = tsMu and tonumber(tsMu:match("%d+%.?%d*")) or 0
		tskill = round(tskill,0)
		if string.find(tsMu, ")") then
			tskill = "\255"..string.char(190)..string.char(140)..string.char(140) .. tskill -- ')' means inferred from lobby rank
		else
		
			-- show privacy mode
			local priv = ""
			if string.find(tsMu, "~") then -- '~' means privacy mode is on
				priv = "\255"..string.char(200)..string.char(200)..string.char(200) .. "*" 		
			end
			
			--show sigma
			if tsSigma then -- 0 is low sigma, 3 is high sigma
				tsSigma=tonumber(tsSigma)
				local tsRed, tsGreen, tsBlue 
				if tsSigma > 2 then
					tsRed, tsGreen, tsBlue = 190, 130, 130
				elseif tsSigma == 2 then
					tsRed, tsGreen, tsBlue = 140, 140, 140
				elseif tsSigma == 1 then
					tsRed, tsGreen, tsBlue = 195, 195, 195
				elseif tsSigma < 1 then
						tsRed, tsGreen, tsBlue = 250, 250, 250
				end
				tskill = priv .. "\255"..string.char(tsRed)..string.char(tsGreen)..string.char(tsBlue) .. tskill
			else
				tskill = priv .. "\255"..string.char(195)..string.char(195)..string.char(195) .. tskill --should never happen
			end
		end
	end
	return tskill
end


function CreatePlayer(playerID)
	
	--generic player data
	local tname,_, tspec, tteam, tallyteam, tping, tcpu, tcountry, trank = Spring_GetPlayerInfo(playerID)
	local _,_,_,_, tside, tallyteam                                      = Spring_GetTeamInfo(tteam)
	local tred, tgreen, tblue  										     = Spring_GetTeamColor(tteam)
	
	--skill
	local tskill 
	tskill = GetSkill(playerID)
	
	--cpu/ping
	tpingLvl = GetPingLvl(tping)
	tcpuLvl  = GetCpuLvl(tcpu)
	tping    = tping * 1000 - ((tping * 1000) % 1)
	tcpu     = tcpu  * 100  - ((tcpu  *  100) % 1)
	
	-- resources
	local energy, energyStorage, energyIncome, metal, metalStorage, metalIncome = 0,1,0,1,0,0
	if aliveAllyTeams[tallyteam] ~= nil  and  (mySpecStatus or myAllyTeamID == tallyteam) then
		energy, energyStorage,_, energyIncome = Spring_GetTeamResources(tteam, "energy")
		metal, metalStorage,_, metalIncome = Spring_GetTeamResources(tteam, "metal")
		energy, metal = math.max(0, math.floor(energy or 0)), math.max(0, math.floor(metal or 0))
		energyStorage, metalStorage = energyStorage or 0, metalStorage or 0
	end
	
	return {
		rank             = trank,
		skill			       = tskill,
		name             = tname,
		team             = tteam,
		allyteam         = tallyteam,
		red              = tred,
		green            = tgreen,
		blue             = tblue,
		dark             = GetDark(tred,tgreen,tblue),
		side             = tside,
		pingLvl          = tpingLvl,
		cpuLvl           = tcpuLvl,
		ping             = tping,
		cpu              = tcpu,
		country          = tcountry,
		dead             = false,
		spec             = tspec,
		ai               = false,
		energy           = energy,
		energyStorage    = energyStorage,
		energyIncome     = energyIncome,
		metal            = metal,
		metalStorage     = metalStorage,
		metalIncome      = metalIncome,
	}
	
end



function CreatePlayerFromTeam(teamID) -- for when we don't have a human player occupying the slot, also when a player changes team (dies)
	
	local _,_, isDead, isAI, tside, tallyteam = Spring_GetTeamInfo(teamID)
	local tred, tgreen, tblue                 = Spring_GetTeamColor(teamID)
	local tname, ttotake, tskill, tai
	local tdead = true

	if isAI then
		local _, name, _, shortName = Spring_GetAIInfo(teamID)
		if not name or name == "" or name == "UNKNOWN" then name = shortName end
		tname = "AI: " .. (name or tostring(teamID))
		ttotake = false
		tdead = isDead
		tai = true
		
	else
	
		if Spring_GetGameSeconds() < 0.1 then
			tname = absentName
			ttotake = false
			tdead = false
		else
			ttotake = IsTakeable(teamID)
		end
		
		tai = false
	end
	
	if tname == nil then
		tname = absentName
	end
	
	tskill = ""
	
	-- resources
	local energy, energyStorage, energyIncome, metal, metalStorage, metalIncome = 0,1,0,1,0,0
	if aliveAllyTeams[tallyteam] ~= nil  and  (mySpecStatus or myAllyTeamID == tallyteam) then
		energy, energyStorage, _, energyIncome = Spring_GetTeamResources(teamID, "energy")
		metal, metalStorage, _, metalIncome = Spring_GetTeamResources(teamID, "metal")
		energy, metal = math.max(0, math.floor(energy or 0)), math.max(0, math.floor(metal or 0))
		energyStorage, metalStorage = energyStorage or 0, metalStorage or 0
	end
	
	return{
		rank             = 8, -- "don't know which" value
		skill			       = tskill,
		name             = tname,
		team             = teamID,
		allyteam         = tallyteam,
		red              = tred,
		green            = tgreen,
		blue             = tblue,
		dark             = GetDark(tred, tgreen, tblue),
		side             = tside,
		totake           = ttotake,
		dead             = tdead,
		spec             = false,
		ai 							 = tai,
		energy           = energy,
		energyStorage    = energyStorage,
		energyIncome     = energyIncome,
		metal            = metal,
		metalStorage     = metalStorage,
		metalIncome      = metalIncome,
	}
	
end

function UpdatePlayerResources()
	local energy, energyStorage, metal, metalStorage = 0, 1, 0 ,1
	local changed = false
	for playerID,_ in pairs(player) do
		if player[playerID].name and not player[playerID].spec and player[playerID].team then
			if aliveAllyTeams[player[playerID].allyteam] ~= nil  and  (mySpecStatus or myAllyTeamID == player[playerID].allyteam) then
				energy, energyStorage,_, energyIncome = Spring_GetTeamResources(player[playerID].team, "energy")
				metal, metalStorage,_, metalIncome = Spring_GetTeamResources(player[playerID].team, "metal")
				if energy == nil then		-- need to be there for when you do /specfullview
					energy, energyStorage, energyIncome, metal, metalStorage, metalIncome = 0, 0, 0, 0, 0, 0
				else
					energy = math.floor(energy)
					metal = math.floor(metal)
					if energy < 0 then energy = 0 end
					if metal < 0 then metal = 0 end
				end
				local data = player[playerID]
				if data.team == myTeamID and not mySpecStatus then
					local count = Spring_GetTeamUnitCount(myTeamID)
					local limit = Spring.GetTeamMaxUnits(myTeamID)
					changed = changed or count ~= data.unitCount or limit ~= data.unitLimit
					data.unitCount, data.unitLimit = count, limit
				end
				changed = changed or data.energy ~= energy or data.energyIncome ~= energyIncome or data.energyStorage ~= energyStorage or data.metal ~= metal or data.metalIncome ~= metalIncome or data.metalStorage ~= metalStorage
				data.energy = energy
				data.energyIncome = energyIncome
				data.energyStorage = energyStorage
				data.metal = metal
				data.metalIncome = metalIncome
				data.metalStorage = metalStorage
			end
		end
	end
	return changed
end

function GetDark(red,green,blue)                  	
	-- Determines if the player color is dark (i.e. if a white outline for the sidePic is needed)
	if red + green*1.2 + blue*0.4 < 0.8 then return true end
	return false
end


function SetOriginalColourNames()
	-- Saves the original team colours associated to team teamID
	for playerID,_ in pairs(player) do
		if player[playerID].name then
			if player[playerID].spec then
				originalColourNames[playerID] = "\255\255\255\255"
			else
				originalColourNames[playerID] = colourNames(player[playerID].team)
			end
		end
	end
end



		
---------------------------------------------------------------------------------------------------
--  Sorting player data
-- note: SPADS ensures that order of playerIDs/teams/allyteams as appropriate reflects TS (mu) order
---------------------------------------------------------------------------------------------------

local function ClearDrawList()
	for i = 1, #drawList do
		drawList[i] = nil
		drawListOffset[i] = nil
	end
end

local function AddDrawEntry(offset, entry)
	local index = #drawList + 1
	drawListOffset[index] = offset
	drawList[index] = entry
end


function SortList()
	local teamList
	local myOldSpecStatus = mySpecStatus
	
	_,_, mySpecStatus,_,_,_,_,_,_ = Spring_GetPlayerInfo(myPlayerID)
	
	-- checks if a team has died
	if mySpecStatus ~= myOldSpecStatus then
		if mySpecStatus == true then
			teamList = Spring_GetTeamList()
			for _, team in ipairs(teamList) do               --
				_,_, isDead = Spring_GetTeamInfo(team)
				if isDead == false then
					Spec(team)
					break
				end
			end
		end
	end
	
	myAllyTeamID = Spring_GetLocalAllyTeamID()
	myTeamID = Spring_GetLocalTeamID()
	
	ClearDrawList()
	vOffset = 0
	
	-- calls the (cascade) sorting for players
	vOffset = SortAllyTeams(vOffset) 
	
	-- calls the sortings for specs if see spec is on
	--if m_chat.active == true then
		vOffset = SortSpecs(vOffset) 
	--end
	
	widgetHeight = vOffset + 3
	if expandDown then widgetPosY = widgetTop - widgetHeight * widgetScale end
	SetModulesPositionX()
	ClampWidgetToView()
	backgroundDirty = true
	mainListDirty = true
	
end


function SortAllyTeams(vOffset)
	-- adds ally teams to the draw list (own ally team first)
	-- (labels and separators are drawn)
	local allyTeamID
	local allyTeamList = Spring_GetAllyTeamList()
	local firstenemy = true
	local isFirstDrawnTeam = true
	allyTeamsCount = table.maxn(allyTeamList)-1
    
	--find own ally team
	vOffset = 12/2.66
	for allyTeamID = 0, allyTeamsCount - 1 do
		if allyTeamID == myAllyTeamID  then
			vOffset = vOffset + labelOffset - 3
			if drawAlliesLabel then
				AddDrawEntry(vOffset, -2)  -- "Allies" label
			  vOffset = SortTeams(allyTeamID, vOffset)+2	-- Add the teams from the allyTeam
			else
			  vOffset = SortTeams(allyTeamID, vOffset-labelOffset)
			end	
			break
		end
	end
	
	
	-- add the others
	for allyTeamID = 0, allyTeamsCount-1 do
		if allyTeamID ~= myAllyTeamID then
			if firstenemy == true then
                vOffset = vOffset + 5
				
				vOffset = vOffset + labelOffset - 3
				AddDrawEntry(vOffset, -3) -- "Enemies" label
				firstenemy = false
			else
				vOffset = vOffset + separatorOffset
				AddDrawEntry(vOffset, -4) -- Enemy teams separator
			end
			vOffset = SortTeams(allyTeamID, vOffset)+2 -- Add the teams from the allyTeam 
		end
	end
	
	
	return vOffset
end

local deadPlayerHeightReduction = 10
function SortTeams(allyTeamID, vOffset)
	-- Adds teams to the draw list (own team first)
	--(teams are not visible as such unless they are empty or AI)
	local teamID
	local teamsList = Spring_GetTeamList(allyTeamID)
	
	--add teams 
	for _,teamID in ipairs(teamsList) do
			AddDrawEntry(vOffset, -1)
			vOffset = SortPlayers(teamID,allyTeamID,vOffset) -- adds players form the team
            local _,_, isDead, _, _, _ = Spring_GetTeamInfo(teamID)
            if isDead then
                vOffset = vOffset - (deadPlayerHeightReduction/2)
            end
	end
	
	return vOffset
end

function SortPlayers(teamID,allyTeamID,vOffset)
	-- Adds players to the draw list (self first)
	
	local playersList       = Spring_GetPlayerList(teamID,true)
	local noPlayer          = true
	local _,_,_, isAi = Spring_GetTeamInfo(teamID)
	
	-- add own player (if not spec)
	if myTeamID == teamID then
		if player[myPlayerID].name ~= nil then
			if mySpecStatus == false then
				vOffset = vOffset + playerOffset
				AddDrawEntry(vOffset, myPlayerID) -- new player (with ID)
				player[myPlayerID].posY = vOffset
				noPlayer = false
			end
		end
	end
	
	-- add other players (if not spec)
	for _,playerID in ipairs(playersList) do
		if playerID ~= myPlayerID then
			if player[playerID].name ~= nil then
				if player[playerID].spec ~= true then
					vOffset = vOffset + playerOffset
					AddDrawEntry(vOffset, playerID) -- new player (with ID)
					player[playerID].posY = vOffset
					noPlayer = false
				end
			end
		end
	end
	
	-- add AI teams
	if isAi == true then
		vOffset = vOffset + playerOffset
		AddDrawEntry(vOffset, 64 + teamID) -- new AI team (instead of players)
		player[64 + teamID].posY = vOffset
		noPlayer = false
	end
	
	-- add no player token if no player found in this team at this point
	if noPlayer == true then
		vOffset = vOffset + playerOffset - (deadPlayerHeightReduction/2)
		AddDrawEntry(vOffset, 64 + teamID)  -- no players team
		player[64 + teamID].posY = vOffset
		if Spring_GetGameFrame() > 0 then
			player[64+teamID].totake = IsTakeable(teamID)
		end
	end
	
	return vOffset
end

function SortSpecs(vOffset)
	-- Adds specs to the draw list
	local playersList = Spring_GetPlayerList(-1,true)
	local noSpec = true
	numberOfSpecs = 0
	for _,playerID in ipairs(playersList) do
		local _,active,spec = Spring_GetPlayerInfo(playerID)
		if spec and active then
			numberOfSpecs = numberOfSpecs + 1
			if player[playerID].name ~= nil then
				
				-- add "Specs" label if first spec
				if noSpec == true then
					vOffset = vOffset + 5
					vOffset = vOffset + labelOffset - 2
					AddDrawEntry(vOffset, -5)
					noSpec = false
					specJoinedOnce = true
					vOffset = vOffset + 4					
				end
				
				-- add spectator
				if specListShow == true then
					vOffset = vOffset + specOffset
					AddDrawEntry(vOffset, playerID)
					player[playerID].posY = vOffset
					noPlayer = false
				end
			end
		end
	end
	
	-- add "Specs" label
	if specJoinedOnce and noSpec then
		vOffset = vOffset + 5
		vOffset = vOffset + labelOffset - 2
		AddDrawEntry(vOffset, -5)
		vOffset = vOffset + 4
	end
	
	return vOffset
end



---------------------------------------------------------------------------------------------------
--  Draw control
---------------------------------------------------------------------------------------------------

-- Hover checks only need the row under the pointer. Neither the tooltip
-- nor the sharing slider should invalidate the texture for the entire team.
local function updateTip(mouseX, mouseY)
	tipText = nil
	local offset = widgetHeight - (mouseY - widgetPosY) / widgetScale
	for i, id in ipairs(drawList) do
		local dy = drawListOffset[i] - offset
		if id >= 0 and dy >= 0 and dy <= 16 then
			local data = player[id]
			local ally = data.allyteam == myAllyTeamID
			if not data.spec then
				if drawList[i - 1] == -1 and not mySpecStatus then
					if ally and m_take.active and data.totake and data.team ~= myTeamID then TakeTip(mouseX) end
					if ally and m_share.active and not data.dead then ShareTip(mouseX, data.team) end
					if drawAllyButton and not data.dead then AllyTip(mouseX, id) end
				end
				if m_resources.active and (mySpecStatus or ally) and aliveAllyTeams[data.allyteam]
					and data.energyStorage and data.energyStorage > 0 then
					ResourcesTip(mouseX, data.energy, data.energyStorage, data.energyIncome,
						data.metal, data.metalStorage, data.metalIncome)
				end
			end
			if m_cpuping.active and data.cpuLvl then
				PingCpuTip(mouseX, data.ping, data.cpu, lastFpsData[id], lastGpuMemData[id], lastSystemData[id], data.name)
			end
			if m_point.active and data.pointTime and (ally or mySpecStatus) then PointTip(mouseX) end
			return
		end
	end
end

local function pushRosterTransform()
	gl.PushMatrix()
	gl.Translate(widgetPosX, widgetPosY, 0)
	gl.Scale(widgetScale, widgetScale, 1)
	gl.Translate(-widgetPosX, -widgetPosY, 0)
end

local function drawRoster()
	pushRosterTransform()
	gl_CallList(Background)
	gl_CallList(MainList)
	gl.PopMatrix()
end

function widget:DrawScreen()
	if Spring_IsGUIHidden() then return end

	-- Multiple live layout changes between frames need only one redraw.
	-- Keep resource and alliance queries on the normal Update cadence.
	if backgroundDirty or not Background or roster.header ~= WG.displayinfo then
		CreateBackground()
		CreateMainList()
		backgroundDirty, mainListDirty = false, false
	end
	if roster.dirty then
		-- Include the blinking takeover arrows and map point indicators.
		local x = math.floor(widgetPosX - (right and 60 or backgroundMargin) * widgetScale)
		local y = math.floor(widgetPosY - 20 * widgetScale)
		local edge = math.ceil(widgetPosX + (widgetWidth + (right and backgroundMargin or 60)) * widgetScale)
		local top = math.ceil(widgetPosY + (widgetHeight + 20) * widgetScale)
		ui.Cache(roster, drawRoster, x, y, edge - x, top - y)
		roster.dirty = false
		roster.mouseX = nil
	end
	ui.DrawCached(roster)
	if shareDrag then
		pushRosterTransform()
		DrawShareSlider()
		gl.PopMatrix()
		return
	end
	local x, y = Spring_GetMouseState()
	if x >= widgetPosX - 57 * widgetScale and x <= widgetPosX + (widgetWidth + 57) * widgetScale
		and y >= widgetPosY and y <= widgetPosY + widgetHeight * widgetScale then
		if x ~= roster.mouseX or y ~= roster.mouseY then
			updateTip(x, y)
			roster.mouseX, roster.mouseY = x, y
		end
		if tipText then DrawTip(x, y) end
	end
end

function CreateLists()

	CheckTime() --this also calls CheckPlayers
	
	UpdateRecentBroadcasters()
	UpdateAlliances()
	GetAliveAllyTeams()
	
	if UpdatePlayerResources() then
		mainListDirty = true
	end
	if HasActiveMainListEffects and HasActiveMainListEffects() then
		mainListDirty = true
	end
	
	--Create lists
	if backgroundDirty or not Background then
		CreateBackground()
		backgroundDirty = false
	end
	if mainListDirty or not MainList then
		CreateMainList()
		mainListDirty = false
	end
end

---------------------------------------------------------------------------------------------------
--  Background gllist
---------------------------------------------------------------------------------------------------

local function DrawRectRound(px,py,sx,sy,cs,ignoreBorder)
	gl.TexCoord(0.8,0.8)
	gl.Vertex(px+cs, py, 0)
	gl.Vertex(sx-cs, py, 0)
	gl.Vertex(sx-cs, sy, 0)
	gl.Vertex(px+cs, sy, 0)
	
	gl.Vertex(px, py+cs, 0)
	gl.Vertex(px+cs, py+cs, 0)
	gl.Vertex(px+cs, sy-cs, 0)
	gl.Vertex(px, sy-cs, 0)
	
	gl.Vertex(sx, py+cs, 0)
	gl.Vertex(sx-cs, py+cs, 0)
	gl.Vertex(sx-cs, sy-cs, 0)
	gl.Vertex(sx, sy-cs, 0)
	
	local offset = 0.05		-- texture offset, because else gaps could show
	
	-- top left
	if (py+((sy-py)*widgetScale) >= vsy-backgroundMargin or px <= backgroundMargin) and ignoreBorder == nil then o = 0.5 else o = offset end
	gl.TexCoord(o,o)
	gl.Vertex(px, sy, 0)
	gl.TexCoord(o,1-o)
	gl.Vertex(px+cs, sy, 0)
	gl.TexCoord(1-o,1-o)
	gl.Vertex(px+cs, sy-cs, 0)
	gl.TexCoord(1-o,o)
	gl.Vertex(px, sy-cs, 0)
	-- top right
	if (py+((sy-py)*widgetScale) >= vsy-backgroundMargin or (px+((sx-px)*widgetScale)) >= vsx-backgroundMargin) and ignoreBorder == nil  then o = 0.5 else o = offset end
	gl.TexCoord(o,o)
	gl.Vertex(px, py, 0)
	gl.TexCoord(o,1-o)
	gl.Vertex(px+cs, py, 0)
	gl.TexCoord(1-o,1-o)
	gl.Vertex(px+cs, py+cs, 0)
	gl.TexCoord(1-o,o)
	gl.Vertex(px, py+cs, 0)
	-- bottom left
	if (py <= backgroundMargin or px <= backgroundMargin) and ignoreBorder == nil  then o = 0.5 else o = offset end
	gl.TexCoord(o,o)
	gl.Vertex(sx, py, 0)
	gl.TexCoord(o,1-o)
	gl.Vertex(sx-cs, py, 0)
	gl.TexCoord(1-o,1-o)
	gl.Vertex(sx-cs, py+cs, 0)
	gl.TexCoord(1-o,o)
	gl.Vertex(sx, py+cs, 0)
	-- bottom right
	if (py <= backgroundMargin or (px+((sx-px)*widgetScale)) >= vsx-backgroundMargin) and ignoreBorder == nil  then o = 0.5 else o = offset end
	gl.TexCoord(o,o)
	gl.Vertex(sx, sy, 0)
	gl.TexCoord(o,1-o)
	gl.Vertex(sx-cs, sy, 0)
	gl.TexCoord(1-o,1-o)
	gl.Vertex(sx-cs, sy-cs, 0)
	gl.TexCoord(1-o,o)
	gl.Vertex(sx, sy-cs, 0)
end
function RectRound(px,py,sx,sy,cs,ignoreBorder)		-- (coordinates work differently than the RectRound func in other widgets)
	gl.Texture(bgcorner)
	gl.BeginEnd(GL.QUADS, DrawRectRound, px,py,sx,sy,cs,ignoreBorder)
	gl.Texture(false)
end

function CreateBackground()
	roster.dirty = true
	
	if Background then
		gl_DeleteList(Background)
	end
	local margin = backgroundMargin
	
	
	local BLcornerX = widgetPosX - margin
	local BLcornerY = widgetPosY - margin
	local TRcornerX = widgetPosX + widgetWidth + margin
	local TRcornerY = widgetPosY + widgetHeight - 1 + margin
	
	if (WG['guishader_api'] ~= nil) then
		local left		= BLcornerX - ((widgetPosX - BLcornerX) * (widgetScale-1))
		local bottom	= BLcornerY - ((widgetPosY - BLcornerY) * (widgetScale-1))
		local right		= TRcornerX - ((widgetPosX - TRcornerX) * (widgetScale-1))
		local top		= TRcornerY - ((widgetPosY - TRcornerY) * (widgetScale-1))
		WG['guishader_api'].InsertRect(left,bottom,right,top,'advplayerlist')
	end
	
	roster.header = WG.displayinfo
	Background = gl_CreateList(function()
		ui.Panel(BLcornerX, BLcornerY, TRcornerX, TRcornerY, roster.header and "top")
	end)
end

---------------------------------------------------------------------------------------------------
--  Main (player) gllist
---------------------------------------------------------------------------------------------------


function CheckTime()
	local period = 0.5
	now = os.clock()
	if  now > (lastTime + period) then
		lastTime = now
		CheckPlayersChange()
		if blink == true then 
			blink = false
		else
			blink = true
		end
		for playerID =0, 63 do
			if player[playerID] ~= nil then
				if player[playerID].pointTime ~= nil then
					if player[playerID].pointTime <= now then
						player[playerID].pointX = nil
						player[playerID].pointY = nil
						player[playerID].pointZ = nil
						player[playerID].pointTime = nil
					end
				end
			end
		end
	end 
end


function CreateMainList()
	roster.dirty = true
	local leader
	
	if MainList then
		gl_DeleteList(MainList)
	end
	MainList = gl_CreateList(function()
		for i, drawObject in ipairs(drawList) do
			if drawObject == -5 then
				specsLabelOffset = drawListOffset[i]
				local specAmount = numberOfSpecs
				if numberOfSpecs == 0 or (specListShow and numberOfSpecs < 10) then 
					specAmount = ""
				end
				DrawLabel("Spectators  "..specAmount, drawListOffset[i], specListShow)
				if Spring.GetGameFrame() <= 0 then
					if specListShow then
						DrawLabelTip("(click to hide specs)", drawListOffset[i])
					else
						DrawLabelTip("(click to show specs)", drawListOffset[i])
					end
				end
			elseif drawObject == -4 then
				DrawSeparator(drawListOffset[i])
			elseif drawObject == -3 then
				DrawLabel("Enemies", drawListOffset[i], true)
			elseif drawObject == -2 then
				DrawLabel("Allies", drawListOffset[i], true)
				if Spring.GetGameFrame() <= 0 then
					DrawLabelTip("(dbl-click playername to track)", drawListOffset[i])
				end
			elseif drawObject == -1 then
				leader = true
			else
				DrawPlayer(drawObject, leader, drawListOffset[i])
				leader = false
			end
		end
	end)
end

function DrawLabel(text, vOffset, drawSeparator)
	local y = widgetPosY + widgetHeight - vOffset + 11
	gl_Color(ui.muted)
	gl_Text(text, widgetPosX + 1, y, 12, "v")
	if drawSeparator and gameStarted then
		gl_Color(1, 1, 1, 0.13)
		gl_Rect(widgetPosX + ui.Width(text, 12) + 7, y, widgetPosX + widgetWidth - 1, y + 1 / widgetScale)
	end
end

function DrawLabelTip(text, vOffset)
	local y = widgetPosY + widgetHeight - vOffset + 11
	gl_Color(0.9, 0.9, 0.9, 0.55)
	gl_Text(text, widgetPosX + widgetWidth - 1, y, 10, "rv")
end

function DrawSeparator(vOffset)
	vOffset = vOffset - 2
	gl_Color(0.55,0.55,0.55,0.45)
	gl_Rect(widgetPosX+2, widgetPosY + widgetHeight -vOffset+(1/widgetScale), widgetPosX + widgetWidth-2, widgetPosY + widgetHeight -vOffset)
	gl_Color(0,0,0,0.3)
	gl_Rect(widgetPosX+2, widgetPosY + widgetHeight -vOffset, widgetPosX + widgetWidth-2, widgetPosY + widgetHeight -vOffset-(1/widgetScale))
	gl_Color(1,1,1)
end

function DrawLabelRightside(text, vOffset)
	local textLength = (gl_GetTextWidth(text)*12)*widgetScale
	gl_Color(1,1,1,0.13)
	gl_Text(text, widgetRight - textLength, widgetPosY + widgetHeight -vOffset+7.5, 12, "n")
end


function RecvPlayerBetList(newPlayerBetList)
	playerBetList = newPlayerBetList or {}
end

function DrawPlayer(playerID, leader, vOffset)
	local rank           = player[playerID].rank
	local skill	         = player[playerID].skill
	local name           = player[playerID].name
	local team           = player[playerID].team
	local allyteam       = player[playerID].allyteam
	local red            = player[playerID].red
	local green          = player[playerID].green
	local blue           = player[playerID].blue
	local dark           = player[playerID].dark
	local pingLvl        = player[playerID].pingLvl
	local cpuLvl         = player[playerID].cpuLvl
	local cpu            = player[playerID].cpu
	local country        = player[playerID].country
	local spec           = player[playerID].spec
	local totake         = player[playerID].totake
	local needm          = player[playerID].needm
	local neede          = player[playerID].neede
	local dead           = player[playerID].dead
	local alliances      = player[playerID].alliances
	local posY           = widgetPosY + widgetHeight - vOffset
	
	local alpha = 0.44-- alpha used to show inactivity for specs
	
	if WG['betfrontend'] ~= nil then
		--playerScores = WG['betfrontend'].GetPlayerScores()
	end
	
	--if mySpecStatus then
		alpha = 0.33
		local alphaActivity = 0
		-- keyboard/mouse activity
		if lastActivity[playerID] ~= nil and type(lastActivity[playerID]) == "number" then
				alphaActivity = (8 - math.floor(now-lastActivity[playerID])) / 5.5
				if alphaActivity > 1 then alphaActivity = 1 end
				if alphaActivity < 0 then alphaActivity = 0 end
				alphaActivity = 0.33 + (alphaActivity*0.21)
				alpha = alphaActivity
		end
		-- camera activity
		if recentBroadcasters[playerID] ~= nil and type(recentBroadcasters[playerID]) == "number" then
			local alphaCam = (13 - math.floor(recentBroadcasters[playerID])) / 8.5
			if alphaCam > 1 then alphaCam = 1 end
			if alphaCam < 0 then alphaCam = 0 end
			alpha = 0.33 + (alphaCam*0.42)
			if alpha < alphaActivity then alpha = alphaActivity end
		end
	--else
	--	alpha = 0.44
	--end

	if (lockPlayerID ~= nil and lockPlayerID == playerID) then -- active
		DrawCamera(posY, true)
	end

	if spec == false then --player
		if not dead and alliances ~= nil and #alliances > 0 then
			DrawAlliances(alliances, posY)
		end
		if leader == true then                              -- take / share buttons
			if mySpecStatus == false then
				if allyteam == myAllyTeamID then
					if m_take.active == true then
						if totake == true and team ~= myTeamID then
							DrawTakeSignal(posY)
						end
					end
					if m_share.active == true and dead ~= true then
						DrawShareButtons(posY, needm, neede)
					end
				end
			else
				if m_indent.active == true and Spring_GetMyTeamID() == team then
					DrawDot(posY)
				end
			end
			gl_Color(red,green,blue,1)
			if m_ID.active == true then
				DrawID(team, posY, dark, dead)
			end
			if m_skill.visible and skill and skill ~= "" then
				DrawSkill(skill, posY, dark, name)
			end
		end
		gl_Color(red,green,blue,1)
		if m_rank.visible then
			DrawRank(rank, posY)
		end
		if m_country.visible and country ~= "" then
			DrawCountry(country, posY)
		end
		if name ~= absentName and m_side.active then
			DrawSidePic(team, playerID, posY, leader)
		end
		gl_Color(red,green,blue,1)
		if m_name.active == true then
			DrawName(name, team, posY, dark, playerID)
		end
		if m_alliance.active == true and drawAllyButton and not mySpecStatus and not dead and team ~= myTeamID then
			DrawAlly(posY, player[playerID].team)
		end
		
		if m_resources.active and aliveAllyTeams[allyteam] ~= nil and player[playerID].energy ~= nil then
			if mySpecStatus or myAllyTeamID == allyteam then
				local e = player[playerID].energy
				local es = player[playerID].energyStorage
				local m = player[playerID].metal
				local ms = player[playerID].metalStorage
				if es and es > 0 then
					DrawResources(e, es, m, ms, posY, dead)
				end
			end
		end
	else -- spectator
		gl_Color(1,1,1,1)
		if specListShow == true and m_name.active == true then
		
			if playerSpecs[playerID] ~= nil and (lockPlayerID ~= nil and lockPlayerID ~= playerID or lockPlayerID == nil) then 
				if recentBroadcasters[playerID] ~= nil and type(recentBroadcasters[playerID]) == "number" then
					DrawCamera(posY, false)
				end
			end
			if playerScores[playerID] ~= nil then
				DrawChips(playerID, posY)
			end
			DrawSmallName(name, team, posY, false, playerID, alpha)
		end		
		
	end
	
	if m_cpuping.active == true then
		if cpuLvl ~= nil then                              -- draws CPU usage and ping icons (except AI and ghost teams)
			DrawPingCpu(pingLvl,cpuLvl,posY,spec,cpu,lastFpsData[playerID])
		end
	end
	
	gl_Color(1,1,1,1)
	if playerID < 64 then
	
		if m_chat.active == true and mySpecStatus == false and spec == false then
			if playerID ~= myPlayerID then
				DrawChatButton(posY)
			end
		end
		
		if m_point.active then
			if player[playerID].pointTime ~= nil then
				if player[playerID].allyteam == myAllyTeamID or mySpecStatus == true then
					--if blink == true then
						DrawPoint(posY, player[playerID].pointTime-now)
					--end
				end
			end
		end
		
	end
	gl_Texture(false)
end

function DrawTakeSignal(posY)

	if blink == true then -- Draws a blinking rectangle if the player of the same team left (/take option)
		if right then
			gl_Color(0.7,0.7,0.7)
			gl_Texture(pics["arrowPic"])
			DrawRect(widgetPosX - 14, posY, widgetPosX, posY + 16)
			gl_Color(1,1,1)
			gl_Texture(pics["takePic"])
			DrawRect(widgetPosX - 57, posY - 15, widgetPosX - 12, posY + 32)
		else
			local leftPosX = widgetPosX + widgetWidth
			gl_Color(0.7,0.7,0.7)
			gl_Texture(pics["arrowPic"])
			DrawRect(leftPosX + 14, posY, leftPosX, posY + 16)
			gl_Color(1,1,1)
			gl_Texture(pics["takePic"])
			DrawRect(leftPosX + 12, posY - 15, leftPosX + 57, posY + 32)
		end
	end	
end

function DrawShareButtons(posY, needm, neede)
	gl_Color(1,1,1,1)
	gl_Texture(pics["unitsPic"])                       -- Share UNIT BUTTON
	DrawRect(m_share.posX + widgetPosX  + 1, posY, m_share.posX + widgetPosX  + 17, posY + 16)
	gl_Texture(pics["energyPic"])                      -- share ENERGY BUTTON
	DrawRect(m_share.posX + widgetPosX  + 17, posY, m_share.posX + widgetPosX  + 33, posY + 16)
	gl_Texture(pics["metalPic"])                       -- share METAL BUTTON
	DrawRect(m_share.posX + widgetPosX  + 33, posY, m_share.posX + widgetPosX  + 49, posY + 16)
	gl_Texture(pics["lowPic"])
	if needm == true then
		DrawRect(m_share.posX + widgetPosX  + 33, posY, m_share.posX + widgetPosX  + 49, posY + 16)
	end
	if neede == true then
		DrawRect(m_share.posX + widgetPosX  + 17, posY, m_share.posX + widgetPosX  + 33, posY + 16)	
	end
	gl_Texture(false)
end


function DrawChatButton(posY)
	gl_Texture(pics["chatPic"])
	DrawRect(m_chat.posX + widgetPosX + 1, posY, m_chat.posX + widgetPosX + 17, posY + 16)	
end

function DrawResources(energy, energyStorage, metal, metalStorage, posY, dead)
	local x = m_resources.posX + widgetPosX + 2
	local width = m_resources.width - 4
	local metalWidth = metalStorage and metalStorage > 0 and width * math.min(1, metal / metalStorage) or 0
	local energyWidth = energyStorage and energyStorage > 0 and width * math.min(1, energy / energyStorage) or 0
	local thickness = dead and 1.5 or 2.5
	gl_Texture(false)
	gl_Color(1, 1, 1, 0.17)
	gl_Rect(x, posY + 4, x + width, posY + 4 + thickness)
	gl_Rect(x, posY + 9, x + width, posY + 9 + thickness)
	gl_Color(0.88, 0.91, 0.92, 1)
	gl_Rect(x, posY + 4, x + metalWidth, posY + 4 + thickness)
	gl_Color(1, 0.87, 0.32, 1)
	gl_Rect(x, posY + 9, x + energyWidth, posY + 9 + thickness)
end

function DrawChips(playerID, posY)
	local xPos = m_name.posX + widgetPosX - 6
	gl_Color(0.75,0.75,0.75,0.8)
	gl_Text(playerScores[playerID].score, xPos-5, posY+4, 9.5, "r")
	gl_Color(1,1,1,1)
	gl_Texture(pics["chipPic"])
	DrawRect(xPos+4, posY+3.5, xPos-2.5, posY + 10)
end

function DrawSidePic(team, playerID, posY, leader)
	local x = m_side.posX + widgetPosX + 1
	if gameStarted then
		gl_Color(1, 1, 1, 0.86)
		gl_Texture(leader and sidePics[team] or pics.notFirstPic)
		DrawRect(x, posY, x + 16, posY + 16)
		gl_Texture(false)
	else
		DrawState(playerID, x, posY)
	end
end

function DrawRank(rank, posY)
	if rank == 0 then
		DrawRankImage(pics["rank0"], posY)
	elseif rank == 1 then
		DrawRankImage(pics["rank1"], posY)
	elseif rank == 2 then
		DrawRankImage(pics["rank2"], posY)
	elseif rank == 3 then
		DrawRankImage(pics["rank3"], posY)
	elseif rank == 4 then
		DrawRankImage(pics["rank4"], posY)
	elseif rank == 5 then
		DrawRankImage(pics["rank5"], posY)
	elseif rank == 6 then
		DrawRankImage(pics["rank6"], posY)
	elseif rank == 7 then
		DrawRankImage(pics["rank7"], posY)
	else
		--DrawRankImage(rank8, posY)
	end
	gl_Color(1,1,1,1)
end

function DrawRankImage(rankImage, posY)
	gl_Color(1,1,1)
	gl_Texture(rankImage)
	DrawRect(m_rank.posX + widgetPosX + 1, posY+1, m_rank.posX + widgetPosX + 15, posY + 15)
	gl_Texture(false)
end


local function RectQuad(px,py,sx,sy)
	local o = 0.008		-- texture offset, because else grey line might show at the edges
	gl.TexCoord(o,1-o)
	gl.Vertex(px, py, 0)
	gl.TexCoord(1-o,1-o)
	gl.Vertex(sx, py, 0)
	gl.TexCoord(1-o,o)
	gl.Vertex(sx, sy, 0)
	gl.TexCoord(o,o)
	gl.Vertex(px, sy, 0)
end
function DrawRect(px,py,sx,sy)
	--local px,py,sx,sy,cs = math.floor(px),math.floor(py),math.ceil(sx),math.ceil(sy),math.floor(cs)
	gl.BeginEnd(GL.QUADS, RectQuad, px,py,sx,sy)
end

function DrawAlly(posY, team)
	if Spring_AreTeamsAllied(team, myTeamID) then
		gl_Color(0,1,0, 0.44)
	else
		gl_Color(1,0,0, 0.44)
	end
	gl_Texture(pics["allyPic"])
	DrawRect(m_alliance.posX + widgetPosX + 3, posY+1, m_alliance.posX + widgetPosX + 17, posY + 15)
end

function DrawCountry(country, posY)
	if country ~= nil and country ~= "??" then
		gl_Texture(flagsDirectory..string.upper(country)..".dds")
		gl_Color(1,1,1)
		DrawRect(m_country.posX + widgetPosX + 1, posY+1, m_country.posX + widgetPosX + 15, posY + 15)
		gl_Texture(false)
	end
end

function DrawDot(posY)
	gl_Color(1,1,1,0.70)
	gl_Texture(pics["currentPic"])
	DrawRect(m_indent.posX + widgetPosX-1 , posY+3, m_indent.posX + widgetPosX + 7, posY + 11)
end

function DrawCamera(posY,active)
	if active ~= nil and active then
		gl_Color(1,1,1,0.7)
	else
		gl_Color(1,1,1,0.13)
	end
	gl_Texture(pics["cameraPic"])
	DrawRect(m_indent.posX + widgetPosX-1.5 , posY+2, m_indent.posX + widgetPosX + 9, posY + 12.4)
end

function colourNames(teamID)
    	nameColourR,nameColourG,nameColourB,nameColourA = Spring_GetTeamColor(teamID)
		R255 = math.floor(nameColourR*255)  --the first \255 is just a tag (not colour setting) no part can end with a zero due to engine limitation (C)
        G255 = math.floor(nameColourG*255)
        B255 = math.floor(nameColourB*255)
        if ( R255%10 == 0) then
                R255 = R255+1
        end
        if( G255%10 == 0) then
                G255 = G255+1
        end
        if ( B255%10 == 0) then
                B255 = B255+1
        end
	return "\255"..string.char(R255)..string.char(G255)..string.char(B255) --works thanks to zwzsg
end 

function DrawState(playerID, posX, posY)
-- note that adv pl list uses a phantom pID for absent players, so this will always show unready for players not ingame
	local ready = (playerReadyState[playerID]==1) or (playerReadyState[playerID]==2) or (playerReadyState[playerID]==-1)
	local hasStartPoint = (playerReadyState[playerID]==4)
	if ai then
		gl_Color(0.1,0.1,0.97,1)
	else 
		if ready then
			gl_Color(0.1,0.95,0.2,1)
		else
			if hasStartPoint then
				gl_Color(1,0.65,0.1,1)
			else
				gl_Color(0.8,0.1,0.1,1)	
			end
		end
	end
	gl_Texture(pics["readyTexture"])
	DrawRect(posX, posY - 1 , posX + 16, posY + 16)
	gl_Color(1,1,1,1)
end

function DrawAlliances(alliances, posY)		-- still a problem is that teams with the same/similar color can be misleading
	local posX = widgetPosX + m_name.posX
	local width = m_name.width / #alliances
	local padding = 2
	for i,playerID in pairs(alliances) do
		if player[playerID] ~= nil and player[playerID].red ~= nil then
			gl_Color(0,0,0,0.25)
			RectRound(posX+(width*(i-1)), posY - 3 , posX + (width*i), posY + 19, 2)
			gl_Color(player[playerID].red, player[playerID].green, player[playerID].blue, 0.5)
			RectRound(posX+(width*(i-1)) + padding, posY - 3 + padding , posX + (width*i)- padding, posY + 19 - padding, 2)
		end
	end
	gl_Color(1,1,1,1)
end

function DrawName(name, team, posY, dark, playerID)
	local data = player[playerID]
	local x = m_name.posX + widgetPosX
	local edge = x + m_name.width - 4
	if not gameStarted then
		local id = playerID >= 64 and playerID - 64 or playerID
		if Spring.GetGameRulesParam("Player" .. id .. "willSub") == 1 then name = name .. " (sub)" end
		if not m_side.active then
			DrawState(playerID, x, posY)
			x = x + 16
		end
	end

	gl_Texture(false)
	if showUnitCount(data) and data.unitCount and data.unitLimit then
		local units = data.unitCount .. "/" .. data.unitLimit
		local size = math.min(statSize, countWidth / math.max(ui.Width(units, 1), 1))
		gl_Color(data.unitCount >= data.unitLimit * 0.95 and ui.red or ui.muted)
		gl_Text(units, edge, posY + 8, size, "rv")
		edge = edge - countWidth - 4
	end
	local r, g, b = Spring_GetTeamColor(team)
	local mix = math.max(0.18, 0.52 - 0.4 * (r * 0.3 + g * 0.59 + b * 0.11))
	gl_Color(r + (1 - r) * mix, g + (1 - g) * mix, b + (1 - b) * mix, 1)
	local size = math.min(15, (edge - x - 4) / math.max(ui.Width(name, 1), 1))
	gl_Text(name, x + 4, posY + 8, size, "v")
	gl_Color(1,1,1,1)
end

function DrawSmallName(name, team, posY, dark, playerID, alpha)
	if team == nil then return end
	local size = math.min(11, (m_name.width - 8) / math.max(ui.Width(name, 1), 1))
	if originalColourNames[playerID] then name = originalColourNames[playerID] .. name end
	if playerSpecs[playerID] then
		local r, g, b = Spring_GetTeamColor(team)
		gl_Color(0.18 + r * 0.82, 0.18 + g * 0.82, 0.18 + b * 0.82, 0.85)
	else
		gl_Color(1, 1, 1, math.min(1, alpha + 0.2))
	end
	gl_Text(name, m_name.posX + widgetPosX + 1, posY + 7, size, "v")
	gl_Color(1, 1, 1, 1)
end

function DrawID(playerID, posY, dark, dead)
	gl_Color(1, 1, 1, dead and 0.4 or 0.64)
	gl_Text(playerID, m_ID.posX + widgetPosX + m_ID.width / 2, posY + 8, dead and 8 or 11, "cv")
	gl_Color(1, 1, 1, 1)
end

function DrawSkill(skill, posY)
	gl_Text(skill, m_skill.posX + widgetPosX + m_skill.width / 2, posY + 8, 9.5, "cv")
	gl_Color(1, 1, 1, 1)
end

function DrawPingCpu(pingLvl, cpuLvl, posY, spec, cpu, fps)
	local x = widgetPosX + m_cpuping.posX
	local split = x + m_cpuping.width - 12
	gl_Texture(pics.pingPic)
	if spec then
		local gray = 0.3 + pingLvl / 15
		gl_Color(gray, gray, gray, 0.2 * pingLvl)
		DrawRect(split, posY + 1, split + 9, posY + 14)
	else
		local color = pingCpuColors[pingLvl]
		gl_Color(color.r, color.g, color.b)
		DrawRect(split, posY + 1, split + 12, posY + 15)
	end

	if cpuText or fps then
		gl_Texture(false)
		local label = tostring(cpuText and math.min(99, cpu) or fps)
		local size = math.min(spec and 11 or statSize, (split - x - 1) / math.max(ui.Width(label, 1), 1))
		gl_Color(0.85, 0.85, 0.85, spec and 0.7 or 1)
		gl_Text(label, split - 1, posY + (spec and 7 or 8), size, "rv")
	else
		gl_Texture(pics.cpuPic)
		if spec then
			local gray = 0.7 + cpu / 135
			gl_Color(gray, gray, gray, 0.1 + 0.14 * cpuLvl)
			DrawRect(x + 2, posY + 1, x + 13, posY + 14)
		else
			local color = pingCpuColors[cpuLvl]
			gl_Color(color.r, color.g, color.b)
			DrawRect(x + 1, posY + 1, x + 14, posY + 15)
		end
	end
end

function DrawPoint(posY,pointtime)
	if right == true then
		gl_Color(1,0,0,pointtime/pointDuration)
		gl_Texture(pics["arrowPic"])
		DrawRect(widgetPosX - 18, posY, widgetPosX - 2, posY+ 14)
		gl_Color(1,1,1,pointtime/pointDuration)
		gl_Texture(pics["pointPic"])
		DrawRect(widgetPosX - 33, posY-1, widgetPosX - 17, posY + 15)
	else
		leftPosX = widgetPosX + widgetWidth
		gl_Color(1,0,0,pointtime/pointDuration)
		gl_Texture(pics["arrowPic"])
		DrawRect(leftPosX + 18, posY, leftPosX + 2, posY + 14)
		gl_Color(1,1,1,pointtime/pointDuration)
		gl_Texture(pics["pointPic"])
		DrawRect(leftPosX + 33, posY-1, leftPosX + 17, posY + 15)
	end
	gl_Color(1,1,1,1)
end

function TakeTip(mouseX)
	if right == true then
		if mouseX >= widgetPosX - 57 * widgetScale  and  mouseX <= widgetPosX - 1 * widgetScale then
			tipText = "Click to take abandoned units"
		end
	else
		local leftPosX = widgetPosX + widgetWidth * widgetScale
		if mouseX >= leftPosX + 1 * widgetScale  and  mouseX <= leftPosX + 57 * widgetScale then
			tipText = "Click to take abandoned units"
		end		
	end
end

function ShareTip(mouseX, team)
	local dx = (mouseX - widgetPosX) / widgetScale - m_share.posX
	local own = team == myTeamID
	if dx < 1 or dx > 49 then return end
	if dx <= 17 then
		tipText = own and "Double click to ask for Unit support" or "Double click to share Units"
	else
		local action = own and "Drag up to ask for " or "Drag up to share "
		tipText = action .. (dx <= 33 and "Energy" or "Metal")
	end
end

function AllyTip(mouseX, playerID)
	if mouseX >= widgetPosX + (m_alliance.posX  + 1) * widgetScale and mouseX <=  widgetPosX + (m_alliance.posX + 11) * widgetScale then		
		if Spring_AreTeamsAllied(player[playerID].team, myTeamID) then
			tipText = "Click to become enemy"
		else
			tipText = "Click to become ally"
		end
	end
end


function ResourcesTip(mouseX, e, es, ei, m, ms, mi)
	if mouseX >= widgetPosX + (m_resources.posX  + 1) * widgetScale and mouseX <=  widgetPosX + (m_resources.posX + m_resources.width) * widgetScale then	
		if e > 1000 then
			e = math.floor(e / 100) * 100
		else
			e = math.floor(e / 10) * 10
		end
		if m > 1000 then
			m = math.floor(m / 100) * 100
		else
			m = math.floor(m / 10) * 10
		end
		ei = math.floor(ei or 0)
		mi = math.floor(mi or 0)
		if ei > 1000 then
			ei = math.floor(ei / 100) * 100
		elseif ei > 100 then
			ei = math.floor(ei / 10) * 10
		end
		if mi > 200 then
			mi = math.floor(mi / 10) * 10
		end
		if e >= 10000 then e = math.floor(e/1000).."k" end
		if m >= 10000 then m = math.floor(m/1000).."k" end
		if ei >= 10000 then ei = math.floor(ei/1000).."k" end
		if mi >= 10000 then mi = math.floor(mi/1000).."k" end
		tipText = "\255\255\255\000+"..ei.."\n\255\255\255\000"..e.."\n\255\255\255\255"..m.."\n\255\255\255\255+"..mi
	end
end


function PingCpuTip(mouseX, pingLvl, cpuLvl, fps, gpumem, system, name)
	local dx = (mouseX - widgetPosX) / widgetScale - m_cpuping.posX
	if dx >= m_cpuping.width - 12 and dx < m_cpuping.width then
		if pingLvl < 2000 then
			pingLvl = pingLvl.." ms"
		elseif pingLvl >= 2000 and pingLvl < 60000 then
			pingLvl = round(pingLvl/1000,0).." sec"
		elseif pingLvl >= 60000 then
			pingLvl = round(pingLvl/60000,0).." min"
		end
		tipText = "Ping: "..pingLvl
	elseif dx >= 0 and dx < m_cpuping.width - 12 then
		tipText = "Cpu: "..cpuLvl.."%"
		if fps ~= nil then 
			tipText = "FPS: "..fps.."    "..tipText
		end
		if gpumem ~= nil then
			tipText = tipText.."    Gpu mem: "..gpumem.."%"
		end
		if system ~= nil then 
			tipText = "\255\255\255\255"..name.."\n\255\233\180\180"..tipText.."\n\255\240\240\240"..system
		end
	end
end

function PointTip(mouseX)
	if right == true then
		if mouseX >= widgetPosX - 28 * widgetScale  and  mouseX <= widgetPosX - 1 * widgetScale then
			tipText = "Click to reach the last point set by the player"
		end
	else
		local leftPosX = widgetPosX + widgetWidth * widgetScale
		if mouseX >= leftPosX + 1 * widgetScale  and  mouseX <= leftPosX + 28 * widgetScale then
			tipText = "Click to reach the last point set by the player"
		end		
	end
end


-- Cache each tip in local coordinates so it follows the mouse without
-- rebuilding either display list when the pointer stays on the same field.
function DrawTip(mouseX, mouseY)
	if tip.label ~= tipText or tip.scale ~= widgetScale then
		ui.Release(tip)
		tip.label, tip.scale = tipText, widgetScale
		local size = 14 * widgetScale
		local pad, step = 7 * widgetScale, 17 * widgetScale
		local lines, width = {}, 0
		for line in tipText:gmatch("[^\r\n]+") do
			lines[#lines + 1] = line
			width = math.max(width, ui.Width(line, size))
		end
		tip.w, tip.h = width + pad * 2, pad * 2 + step * #lines
		tip.list = gl_CreateList(function()
			ui.Panel(0, 0, tip.w, tip.h)
			gl_Color(ui.text)
			for i, line in ipairs(lines) do
				gl_Text(line, pad, tip.h - pad - (i - 0.5) * step, size, "v")
			end
			gl_Color(1, 1, 1, 1)
		end)
	end
	local x = right and mouseX - tip.w - 15 * widgetScale or mouseX + 22 * widgetScale
	local y = mouseY + 26 * widgetScale - tip.h
	gl.PushMatrix()
	gl.Translate(math.max(0, math.min(vsx - tip.w, x)), math.max(0, math.min(vsy - tip.h, y)), 0)
	gl_CallList(tip.list)
	gl.PopMatrix()
end

---------------------------------------------------------------------------------------------------
-- The slider changes with the mouse. Draw it directly over the cached roster.
---------------------------------------------------------------------------------------------------

local function updateShare(drag, y)
	local stock, storage = Spring_GetTeamResources(myTeamID, drag.kind)
	local available = stock or 0
	if drag.team == myTeamID then
		available = (storage or 0) - available
	end
	local position = math.max(0, math.min(sliderTravel, (y - drag.origin) / widgetScale))
	-- Keep the displayed amount when releasing without further movement.
	if position ~= drag.position then
		drag.position = position
		drag.amount = math.floor(available * position / sliderTravel + 1e-8)
	end
	if drag.team ~= myTeamID then
		-- Match game_prevent_excessive_share.lua without changing synced rules.
		local current, capacity, _, _, _, threshold = Spring_GetTeamResources(drag.team, drag.kind)
		if current and capacity and threshold then
			available = math.min(available, capacity * threshold - current)
		end
	end
	drag.amount = math.max(0, math.min(drag.amount, math.floor(available)))
end

local function startShare(target, kind, y)
	shareDrag = {
		sender = myTeamID, team = target.team, target = target, kind = kind,
		origin = y, position = 0, amount = 0,
	}
end

function DrawShareSlider()
	local drag = shareDrag
	local energy = drag.kind == "energy"
	local x = widgetPosX + m_share.posX + (energy and 17 or 33)
	local y = widgetPosY + widgetHeight - drag.target.posY
	gl_Color(1, 1, 1, 1)
	gl_Texture(pics.barPic)
	DrawRect(x - 1, y - 3, x + 17, y + sliderTravel + 19)
	y = y + drag.position
	gl_Texture(energy and pics.energyPic or pics.metalPic)
	DrawRect(x, y, x + 16, y + 16)
	gl_Texture(false)
	local label = tostring(drag.amount)
	local width = math.max(44, ui.Width(label, 14) + 10)
	local left = right and x - width or x + 16
	gl_Color(0.03, 0.04, 0.05, 0.95)
	gl_Rect(left, y - 1, left + width, y + 17)
	gl_Color(1, 1, 1, 1)
	gl_Text(label, left + width / 2, y + 8, 14, "cv")
end

function GetCpuLvl(cpuUsage)

	-- set the 5 cpu usage levels (green to red)

	if cpuUsage < 0.15 then return 1
	elseif cpuUsage < 0.3 then return 2
	elseif cpuUsage < 0.45 then return 3
	elseif cpuUsage < 0.65 then return 4
	else return 5
	end

end

function GetPingLvl(ping)

	-- set the 5 ping levels (green to red)

	if ping < 0.15 then return 1
	elseif ping < 0.3 then return 2
	elseif ping < 0.7 then return 3
	elseif ping < 1.5 then return 4
	else return 5
	end
end

function HasActiveMainListEffects()
	for playerID, activityTime in pairs(lastActivity) do
		if type(activityTime) == "number" and now - activityTime < 8 then
			return true
		end
	end
	for _, _ in pairs(recentBroadcasters) do
		return true
	end
	for playerID, data in pairs(player) do
		if data.totake or data.pointTime ~= nil then
			return true
		end
	end
	return false
end


	---------------------------------------------------------------------------------------------------
--  Mouse 
---------------------------------------------------------------------------------------------------

local prevClickedName
local clickedName

function widget:MousePress(x,y,button) --super ugly code here
	local t = false       -- true if the object is a team leader
	local clickedPlayer
	local posY
	local clickTime = totalTime
	if button == 1 then
		local alt,ctrl,meta,shift = Spring.GetModKeyState() 
		local doubleClickTeam = unitClickTeam
		unitClickTeam = nil
		-- spectators label onclick
		posY = widgetPosY + widgetHeight - specsLabelOffset
		if numberOfSpecs > 0 and IsOnRect(x, y, widgetPosX + 2, posY+2, widgetPosX + widgetWidth - 2, posY+20) then
			specListShow = not specListShow
			SortList()
			CreateLists()
			return true 
		end 
		
		for _,i in ipairs(drawList) do  -- i = object #
			if i > -1 then
				clickedPlayer = player[i]
				clickedPlayer.id = i
				clickedName = clickedPlayer.name
				posY = widgetPosY + widgetHeight - clickedPlayer.posY
			end
			
			if mySpecStatus == true then
				
				if i == -1 then
					t = true
				else
					t = false
					if m_point.active  then
						if i > -1 and i < 64 then
							if clickedPlayer.pointTime ~= nil then
								if right == true then
									if IsOnRect(x,y, widgetPosX - 33, posY - 2,widgetPosX - 17, posY + 16) then                           --point button
										Spring.SetCameraTarget(clickedPlayer.pointX,clickedPlayer.pointY,clickedPlayer.pointZ,1)          --                                       --
										return true                                                                                       --
									end                                                                                                   --
								else                                                                                                      --
									if IsOnRect(x,y, widgetPosX + widgetWidth + 17, posY-2,widgetPosX + widgetWidth + 33, posY + 16) then --
										Spring.SetCameraTarget(clickedPlayer.pointX,clickedPlayer.pointY,clickedPlayer.pointZ,1)                                                  --
										return true
									end
								end
							end
						end
					end
				end
				if i>-1 and i<64 then
					if m_name.active and clickedPlayer.name ~= absentName and IsOnRect(x, y, m_name.posX + widgetPosX +1, posY, m_name.posX + widgetPosX + m_name.width, posY+16) then
						if ctrl then 
							Spring_SendCommands{"toggleignore "..clickedPlayer.name} 
							return true 
						end

						if (mySpecStatus or player[i].allyteam == myAllyTeamID) and clickTime - prevClickTime < dblclickPeriod and clickedName == prevClickedName then 
							LockCamera(i)
							prevClickedName = ''
							if not clickedPlayer.spec then 
								Spring_SendCommands{"specteam "..clickedPlayer.team}
							end
							SortList()
							CreateLists()
							return true
						end 
						prevClickedName = clickedName
					end
				end 
				
			else
				if t == true then
					if clickedPlayer.allyteam == myAllyTeamID then
						if m_take.active == true then
							if clickedPlayer.totake == true then
								if right == true then
									if IsOnRect(x,y, widgetPosX - 57, posY ,widgetPosX - 12, posY + 17) then                            --take button
										Take(clickedPlayer.team, clickedPlayer.name, i)                                                                                             --
										return true                                                                                        --
									end                                                                                                    --
								else                                                                                                       --
									if IsOnRect(x,y, widgetPosX + widgetWidth + 12, posY ,widgetPosX + widgetWidth + 57, posY + 17) then  --
										Take(clickedPlayer.team, clickedPlayer.name, i)                                                                                             --
										return true
									end
								end
							end
						end
						if m_share.active == true and clickedPlayer.dead ~= true then
							if IsOnRect(x, y, m_share.posX + widgetPosX +1, posY, m_share.posX + widgetPosX +17,posY+16) then       -- share units button
								if doubleClickTeam ~= clickedPlayer.team or clickTime - unitClickTime > dblclickPeriod then
									unitClickTeam, unitClickTime = clickedPlayer.team, clickTime
								elseif clickedPlayer.team == myTeamID then
									Spring_SendCommands("say a: I need unit support!")
								else
									local units = Spring.GetSelectedUnits()
									if #units == 0 then return true end
									Spring_SendCommands("say a: I gave "..#units.." units to "..clickedPlayer.name..".")
									for _, uid in ipairs(units) do
										local ux, uy, uz = Spring.GetUnitPosition(uid)
										Spring.MarkerAddPoint(ux, uy, uz)
									end
									Spring_ShareResources(clickedPlayer.team, "units")
								end
								return true
							end
							if IsOnRect(x, y, m_share.posX + widgetPosX +17, posY, m_share.posX + widgetPosX +33,posY+16) then      -- share energy button (initiates the slider)
								startShare(clickedPlayer, "energy", y)
								return true
							end
							if IsOnRect(x, y, m_share.posX + widgetPosX +33, posY, m_share.posX + widgetPosX +49,posY+16) then      -- share metal button (initiates the slider)
								startShare(clickedPlayer, "metal", y)
								return true
							end
						end
					end
				end
				if i == -1 then
					t = true
				else
					t = false
					if i > -1 and i < 64 then
						--chat button
						if m_chat.active == true then
							if IsOnRect(x, y, m_chat.posX + widgetPosX +1, posY, m_chat.posX + widgetPosX +17,posY+16) then
								Spring_SendCommands("chatall","pastetext /w "..clickedPlayer.name..' \1')
								return true 
							end
						end 
						--ally button
						if m_alliance.active == true and drawAllyButton and not mySpecStatus and player[i] ~= nil and player[i].dead ~= true and i ~= myPlayerID then    
							if IsOnRect(x, y, m_alliance.posX + widgetPosX +1, posY, m_alliance.posX + widgetPosX + m_alliance.width,posY+16) then
								if Spring_AreTeamsAllied(player[i].team, myTeamID) then
									Spring_SendCommands("ally "..player[i].allyteam.." 0")
								else
									Spring_SendCommands("ally "..player[i].allyteam.." 1")
								end
								return true 
							end
						end
						--point
						if m_point.active then
							if clickedPlayer.pointTime ~= nil then
								if clickedPlayer.allyteam == myAllyTeamID then
									if right == true then
										if IsOnRect(x,y, widgetPosX - 28, posY - 1,widgetPosX - 12, posY + 17) then
											Spring.SetCameraTarget(clickedPlayer.pointX,clickedPlayer.pointY,clickedPlayer.pointZ,1)
											return true
										end
									else
										if IsOnRect(x,y, widgetPosX + widgetWidth + 12, posY-1,widgetPosX + widgetWidth + 28, posY + 17) then
											Spring.SetCameraTarget(clickedPlayer.pointX,clickedPlayer.pointY,clickedPlayer.pointZ,1)
											return true
										end
									end
								end
							end
						end
						--name
						if m_name.active and clickedPlayer.name ~= absentName and IsOnRect(x, y, m_name.posX + widgetPosX +1, posY, m_name.posX + widgetPosX + m_name.width, posY+12)  then
							if ctrl then 
								Spring_SendCommands{"toggleignore "..clickedPlayer.name} 
								return true 
							end
							if (mySpecStatus or player[i].allyteam == myAllyTeamID) and clickTime - prevClickTime < dblclickPeriod and clickedName == prevClickedName then 
								LockCamera(i)
								prevClickedName = ''
								if not clickedPlayer.spec then
									Spring_SendCommands{"specteam "..clickedPlayer.team}
								end
								SortList()
								CreateLists()
								return true
							end 
							prevClickedName = clickedName
						end
					end
				end
			end
		end
	end
	prevClickTime = clickTime
end

function widget:MouseMove(x, y)
	if not shareDrag then return end
	local previous = shareDrag.amount
	updateShare(shareDrag, y)
	if playSounds and previous ~= shareDrag.amount then
		if not shareDrag.lastSound or totalTime - shareDrag.lastSound > 0.05 then
			shareDrag.lastSound = totalTime
			Spring.PlaySoundFile(sliderdrag, 0.3, "ui")
		end
	end
end

function widget:MouseRelease(x, y, button)
	if button ~= 1 or not shareDrag then return end
	local drag = shareDrag
	shareDrag = nil
	roster.mouseX = nil
	if mySpecStatus or drag.sender ~= Spring_GetMyTeamID() or drag.target.dead
		or drag.target.spec or drag.team ~= drag.target.team then return end
	-- A fast drag can deliver only press and release, without a move event.
	updateShare(drag, y)
	if drag.team == myTeamID then
		local label = drag.kind == "energy" and "Energy" or "Metal"
		local quantity = drag.amount > 0 and (drag.amount .. " ") or ""
		Spring_SendCommands("say a: I need " .. quantity .. label .. "!")
	elseif drag.position > 0 and Spring_AreTeamsAllied(myTeamID, drag.team) then
		if drag.amount == 0 then
			Echo("No " .. drag.kind .. " to share. Check your stock and the ally's sharing threshold.")
			return
		end
		Spring_ShareResources(drag.team, drag.kind, drag.amount)
		Spring_SendCommands("say a: Sending "..drag.amount.." "..drag.kind.." to "..drag.target.name)
	end
end

function Spec(teamID)
	Spring_SendCommands{"specteam "..teamID}
	specTarget = teamID
	SortList()
end

function IsOnRect(x, y, BLcornerX, BLcornerY,TRcornerX,TRcornerY)
	
	-- calc scale offset
	BLcornerX = BLcornerX - ((widgetPosX - BLcornerX) * (widgetScale-1))
	BLcornerY = BLcornerY - ((widgetPosY - BLcornerY) * (widgetScale-1))
	TRcornerX = TRcornerX - ((widgetPosX - TRcornerX) * (widgetScale-1))
	TRcornerY = TRcornerY - ((widgetPosY - TRcornerY) * (widgetScale-1))
	
	-- check if the mouse is in a rectangle
	return x >= BLcornerX and x <= TRcornerX
	                      and y >= BLcornerY
	                      and y <= TRcornerY
end

---------------------------------------------------------------------------------------------------
--  Save/load
---------------------------------------------------------------------------------------------------

function widget:GetConfigData(data)      -- save
	if m_side ~= nil then
		
		--put module.active into a table
		local m_active_Table = {}
		for n,module in pairs(modules) do
			m_active_Table[module.name] = module.active
		end
	
		local settings = {
			--view
			customScale        = customScale,
			widgetScale        = widgetScale,
			vsx                = vsx,
			vsy                = vsy,
			widgetRelRight	   = widgetRelRight, 
			widgetPosX         = widgetPosX,
			widgetPosY         = widgetPosY,
			widgetRight        = widgetRight,
			widgetTop          = widgetTop,
			expandDown         = expandDown,
			expandLeft         = expandLeft,
			specListShow       = specListShow,
			m_pointActive      = m_point.active,
			m_takeActive       = m_take.active,
			m_seespecActive    = m_seespec.active,
			m_active_Table	   = m_active_Table,
			cpuText            = cpuText,
			lockPlayerID       = lockPlayerID,
			specListShow       = specListShow,
			gameFrame          = Spring.GetGameFrame(),
			lastSystemData     = lastSystemData,
			alwaysHideSpecs    = alwaysHideSpecs,
			--lockcameraHideEnemies = lockcameraHideEnemies,
			--lockcameraLos      = lockcameraLos,
		}
		
		return settings
	end
end

function widget:SetConfigData(data)      -- load
	if data.customScale ~= nil then
		customScale = data.customScale
	end

	if data.specListShow ~= nil then
		specListShow = data.specListShow
	end

	if data.alwaysHideSpecs ~= nil then
		alwaysHideSpecs = data.alwaysHideSpecs
	end

	if data.lockcameraHideEnemies ~= nil then
		--lockcameraHideEnemies = data.lockcameraHideEnemies
	end

	if data.lockcameraLos ~= nil then
		--lockcameraLos = data.lockcameraLos
	end

	--view
	if data.expandDown ~= nil and data.widgetRight ~= nil then
		expandDown   = data.expandDown
		expandLeft   = data.expandLeft
		specListShow = data.specListShow
		-- Old saves stored the inside edge including a scaled margin.
		-- Dock near-edge positions again, leaving manually moved panels alone.
		local previousHeight = data.vsy or vsy
		local snap = data.widgetScale and backgroundMargin * data.widgetScale + 0.5
			or 1.6 * backgroundMargin * math.max(1, previousHeight / 576 * 0.7 * customScale)
		if expandDown then
			local offset = previousHeight - data.widgetTop
			widgetTop = vsy - (offset <= snap and 0 or offset)
		else
			widgetPosY = data.widgetPosY <= snap and 0 or data.widgetPosY
		end
		if expandLeft then
			local offset = data.widgetRelRight or 0
			widgetRelRight = offset <= snap and 0 or offset
		else
			widgetPosX = data.widgetPosX <= snap and 0 or data.widgetPosX
		end
	end
	if data.lockPlayerID ~= nil and Spring.GetGameFrame()>0 then
		lockPlayerID = data.lockPlayerID
		if lockPlayerID and not select(3,Spring_GetPlayerInfo(lockPlayerID)) then
			if not lockcameraHideEnemies then
				if not fullView then
					Spring.SendCommands("specfullview")
					if lockcameraLos and mySpecStatus and Spring.GetMapDrawMode()=="los" then
						Spring.SendCommands("togglelos")
					end
				end
			else
				if fullView then
					Spring.SendCommands("specfullview")
					if lockcameraLos and mySpecStatus and Spring.GetMapDrawMode()~="los" then
						Spring.SendCommands("togglelos")
					end
				end
			end
		end
	end
	if data.cpuText ~= nil then
		cpuText = data.cpuText
	end
	
	--not technically modules
	m_point.active = true -- m_point.default doesnt work
	if data.m_pointActive ~= nil then
		m_point.active = data.m_pointActive
	end
	m_take.active = true -- m_take.default doesnt work
	if data.m_takeActive ~= nil then
		m_take.active = data.m_takeActive
	end
	m_seespec.active = true -- m_seespec.default doesnt work
	if data.m_seespecActive ~= nil then
		m_seespec.active = data.m_seespecActive
	end
	--load module.active from table
	local m_active_Table = data.m_active_Table or {}
	for name,active in pairs(m_active_Table) do
		--find module with matching name 
		for _,module in pairs(modules) do
			if module.name == name then
				if name == "ally" then	-- needs to be always active (some aready stored it as false before, this makes sure its corrected)
					module.active = true
				else
					module.active = module.default
					if active ~= nil then
						module.active = active
					end
				end
			end
		end
	end
	
	if data.lastSystemData ~= nil and data.gameFrame ~= nil and data.gameFrame <= Spring.GetGameFrame() and data.gameFrame > Spring.GetGameFrame()-300 then
		lastSystemData = data.lastSystemData
	end
end

function widget:TextCommand(command)
	if (string.find(command, "cputext") == 1  and  string.len(command) == 7) then
		cpuText = not cpuText
	end
	if (string.find(command, "alwayshidespecs") == 1  and  string.len(command) == 15) then
		alwaysHideSpecs = not alwaysHideSpecs
		if alwaysHideSpecs then
			Spring.Echo("AdvPlayersList: always hiding specs")
			specListShow = false
		else
			Spring.Echo("AdvPlayersList: not always hiding specs")
		end
	end
end

---------------------------------------------------------------------------------------------------
--  Player related changes
---------------------------------------------------------------------------------------------------

function CheckPlayersChange()
	local sorting = false
	for i = 0,63 do
		local name,active,spec,teamID,allyTeamID,pingTime,cpuUsage, country, rank = Spring_GetPlayerInfo(i)
		if active == false then
			if player[i].name ~= nil then                                             -- NON SPEC PLAYER LEAVING
				if player[i].spec==false then
					if player[i].team and #Spring_GetPlayerList(player[i].team, true) == 0 then
						player[player[i].team + 64] = CreatePlayerFromTeam(player[i].team)
						sorting = true
					end
				end
				player[i].name = nil
				player[i] = {}
				sorting = true
			end
		elseif active == true and name ~= nil then
			if spec ~= player[i].spec then                                           -- PLAYER SWITCHING TO SPEC STATUS
				if spec == true then
					if player[i].team and #Spring_GetPlayerList(player[i].team, true) == 0 then   -- (update the no players team)
						player[player[i].team + 64] = CreatePlayerFromTeam(player[i].team)
					end
					player[i].team = nil                                                 -- remove team
				end
				player[i].spec = spec                                                  -- consider player as spec
				sorting = true
			end
			if teamID ~= player[i].team then                                               -- PLAYER CHANGING TEAM
				if player[i].team and #Spring_GetPlayerList(player[i].team, true) == 0 then           -- check if there is no more player in the team + update
					player[player[i].team + 64] = CreatePlayerFromTeam(player[i].team)         
				end
				player[i].team = teamID
				player[i].red, player[i].green, player[i].blue = Spring_GetTeamColor(teamID)
				player[i].dark = GetDark(player[i].red, player[i].green, player[i].blue)
				player[i].skill = GetSkill(i)
				sorting = true
			end
			if player[i].name == nil then
				player[i] = CreatePlayer(i)
			end
			if allyTeamID ~= player[i].allyteam then
				player[i].allyteam = allyTeamID
				updateTake(allyTeamID)
				sorting = true
			end
			
			-- Update stall / cpu / ping info for each player
			if player[i].spec == false then
				player[i].needm   = GetNeed("metal",player[i].team)
				player[i].neede   = GetNeed("energy",player[i].team)
				player[i].rank = rank
			else
				player[i].needm   = false
				player[i].neede   = false
			end
			player[i].pingLvl = GetPingLvl(pingTime)
			player[i].cpuLvl  = GetCpuLvl(cpuUsage)
			player[i].ping    = pingTime*1000-((pingTime*1000)%1)
			player[i].cpu     = cpuUsage*100-((cpuUsage*100)%1)
		end
		
		if teamID and Spring_GetGameFrame() > 0 then
			local totake = IsTakeable(teamID)
			player[i].totake = totake
			if totake then
				sorting = true	
			else
				player[i].name = name
			end
		end
	end

	if sorting == true then    -- sorts the list again if change needs it
		SortList()
	end

end



function GetNeed(resType,teamID)
	local current, _, pull, income = Spring_GetTeamResources(teamID, resType)
		if current == nil then return false end
	local loss =  pull - income
	if loss > 0 then
		if loss*5 > current then
			return true
		end
	end
	return false
end

local reportTake = false
local tookTeamID
local tookTeamName
local tookFrame = -120

function updateTake(allyTeamID)
	for i = 0,teamN-1 do
		if player[i + 64].allyteam == allyTeamID then
			player[i + 64] = CreatePlayerFromTeam(i)
		end
	end
end

function Take(teamID,name, i)

	-- sends the /take command to spring
	reportTake = true
	tookTeamID = teamID
	tookTeamName = name
	tookFrame = Spring.GetGameFrame()
	
	Spring_SendCommands("luarules take2 " .. teamID)
	return
end

function widget:TeamDied(teamID)
	player[teamID+64]        = CreatePlayerFromTeam(teamID)
	SortList()
end

---------------------------------------------------------------------------------------------------
--  Take related stuff
---------------------------------------------------------------------------------------------------

function IsTakeable(teamID)
	if not mySpecStatus and teamID == myTeamID then return false end
	if Spring_GetTeamRulesParam(teamID, "numActivePlayers") == 0 then
		local units = Spring_GetTeamUnitCount(teamID)
		local energy = Spring_GetTeamResources(teamID,"energy")
		local metal = Spring_GetTeamResources(teamID,"metal")
		if units and energy and metal then
			if (units > 0) or (energy > 1000) or (metal > 100) then			
				return true
			end
		end
	else
		return false					
	end
end



--timers
local timeCounter = 0
local updateRate = 0.75
local updateRatePreStart = 0.25
local lastTakeMsg = -120

function widget:Update(delta) --handles takes & related messages
	totalTime = totalTime + delta 
	timeCounter = timeCounter + delta
	curFrame = Spring_GetGameFrame()
	mySpecStatus,fullView,_ = Spring.GetSpectatingState()

	if sceduledSpecFullView ~= nil then	-- this is needed else the minimap/world doesnt update properly
		Spring.SendCommands("specfullview")
		sceduledSpecFullView = sceduledSpecFullView - 1
		if sceduledSpecFullView == 0 then
			sceduledSpecFullView = nil
		end
	end

	if lockPlayerID ~= nil then
		Spring.SetCameraState(Spring.GetCameraState(), transitionTime)
	end
	
	if curFrame >= 30 + tookFrame then
		if lastTakeMsg + 120 < tookFrame and reportTake then 
			local teamID = tookTeamID
			local afterE = Spring_GetTeamResources(teamID,"energy")
			local afterM = Spring_GetTeamResources(teamID, "metal")
			local afterU = Spring_GetTeamUnitCount(teamID)
	
			local toSay = "say a: I took " .. tookTeamName .. ". "
		
			if afterE and afterM and afterU then
				if afterE > 1.0 or afterM > 1.0 or  afterU > 0 then
					toSay = toSay .. "Left  " .. math.floor(afterU) .. " units, " .. math.floor(afterE) .. " energy and " .. math.floor(afterM) .. " metal."
				end
			end
			
			Spring_SendCommands(toSay)
		
			for j = 0,127 do
				if player[j].allyteam == myAllyTeamID then
					if player[j].totake == true then
						player[j] = CreatePlayerFromTeam(player[j].team)
						SortList()
					end
				end
			end	

			lastTakeMsg = tookFrame
			reportTake = false
		else
			reportTake = false
		end
	end
	
	-- update lists to take account of allyteam faction changes before gamestart
	if not curFrame or curFrame <=0 then 
		if timeCounter < updateRatePreStart then
			return
		else
			timeCounter = 0
			SetSidePics() --if the game hasn't started, update factions
			CreateLists()
		end
	end
	
	-- update lists every now and then, just to make sure
	if timeCounter < updateRate then
		return
	else
		timeCounter = 0
		CreateLists()
	end
end


---------------------------------------------------------------------------------------------------
--  Other callins
---------------------------------------------------------------------------------------------------

function updateWidgetScale()
	if customScale < 0.6 then
		customScale = 0.6
	end
	widgetScale = ui.Scale(vsx, vsy) * 0.7 * customScale
end

function widget:ViewResize(viewSizeX, viewSizeY)
	tip.label = nil
	local rightMargin = vsx - (widgetPosX + (widgetWidth * widgetScale))
	local topMargin = vsy - (widgetPosY + (widgetHeight * widgetScale))
	local oldMargin = backgroundMargin * widgetScale + 0.5
	vsx, vsy = viewSizeX, viewSizeY
	updateWidgetScale()
	local margin = backgroundMargin * widgetScale
	if expandDown then
		widgetPosY = vsy - widgetHeight * widgetScale - (topMargin <= oldMargin and margin or topMargin)
	elseif widgetPosY <= oldMargin then
		widgetPosY = margin
	end
	if expandLeft then
		widgetRelRight = rightMargin <= oldMargin and margin or rightMargin
		widgetPosX = vsx - widgetWidth * widgetScale - widgetRelRight
	elseif widgetPosX <= oldMargin then
		widgetPosX = margin
	end
	ClampWidgetToView()
	backgroundDirty = true
	mainListDirty = true
end

function widget:MapDrawCmd(playerID, cmdType, px, py, pz)           -- get the points drawn (to display point indicator)
	if m_point.active then
		if cmdType == "point" then
			player[playerID].pointX = px
			player[playerID].pointY = py
			player[playerID].pointZ = pz
			player[playerID].pointTime = now + pointDuration
		end
	end
	
	local osClock = os.clock()
	if cmdType == 'line' then
		--mapDrawNicknameTime[playerID] = osClock
		--AddCommandSpotter('map_draw', x, y, z, osClock, false, playerID)
	end
end
