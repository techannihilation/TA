-- modinclude("colors.h.lua")

local versionNumber = "6.32"

function widget:GetInfo()
	return {
		name      = "Defense Range",
		desc      = "[v" .. string.format("%s", versionNumber ) .. "] Displays range of defenses (enemy and ally)",
		author    = "very_bad_soldier",
		date      = "October 21, 2007",
		license   = "GNU GPL v2",
		layer     = -10000000,
		enabled   = true
	}
end

--[[
changelog:
6.3: heightboost support. missing ba floating turrets added (thx to nixa)
6.2: speed-up by cpu culling
6.12: bugfix (BA Ambusher working)
6.11: added missing water units to BA (torpLauncher/FHLT/FRocketTower)
6.1: -XTA-support added (thx to manolo_)
	 -load/save fixed
	 --]]
	 
-- CONFIGURATION
local debug = false --generates debug message

local modConfig, colorConfig = include("Configs/defensive_range_defs.lua")
	
local state = {}
state["screenx"], state["screeny"] = widgetHandler:GetViewSizes()
state["curModID"] = nil
state["myPlayerID"] = nil

--Button display configuration
--position only relevant if no saved config data found
local buttonConfig = {}
buttonConfig["enabled"] = { ally = { ground = false, air = false, nuke = false }, enemy = { ground = true, air = true, nuke = true } }

buttonConfig["baseColorEnemy"] = { 0.6, 0.0, 0.0, 0.6 }
buttonConfig["baseColorAlly"] = { 0.0, 0.3, 0.0, 0.6 }
buttonConfig["enabledColorAlly"] = { 0.0, .80, 0.0, 1.9 }
buttonConfig["enabledColorEnemy"] = { 1.00, 0.0, 0.0, 0.95 }

local rangeCircleList
local refreshRanges = true

local defences = {}	
local currentModConfig = {}
local buttons = {}

local updateTimes = {}
updateTimes["remove"] = 0
updateTimes["line"] = 0
updateTimes["removeInterval"] = 1 --configurable: seconds for the ::update loop

local circleDivs = 40

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
local GL_LINE_LOOP          = GL.LINE_LOOP
local glBeginEnd            = gl.BeginEnd
local glColor               = gl.Color
local glDepthTest           = gl.DepthTest
local glDrawGroundCircle    = gl.DrawGroundCircle
local glDrawGroundQuad      = gl.DrawGroundQuad
local glLineWidth           = gl.LineWidth
local glTexRect             = gl.TexRect
local glText                = gl.Text
local glTranslate           = gl.Translate
local glVertex              = gl.Vertex
local glAlphaTest			= gl.AlphaTest
local glBlending			= gl.Blending
local glRect				= gl.Rect
local glCallList		 	= gl.CallList
local glCreateList			= gl.CreateList
local glDeleteList			= gl.DeleteList

local huge                  = math.huge
local max					= math.max
local min					= math.min
local sqrt					= math.sqrt
local abs					= math.abs
local lower                 = string.lower
local sub                   = string.sub
local upper                 = string.upper
local floor                 = math.floor
local format                = string.format
local PI                    = math.pi
local cos                   = math.cos
local sin                   = math.sin

local spEcho                = Spring.Echo
local spGetGameSeconds      = Spring.GetGameSeconds
local spGetMouseState       = Spring.GetMouseState
local spGetMyPlayerID       = Spring.GetMyPlayerID
local spGetPlayerInfo       = Spring.GetPlayerInfo
local spGetPositionLosState = Spring.GetPositionLosState
local spGetUnitDefID        = Spring.GetUnitDefID
local spGetUnitPosition     = Spring.GetUnitPosition
local spTraceScreenRay      = Spring.TraceScreenRay

local spGetMyTeamID			= Spring.GetMyTeamID
local spGetGroundHeight 	= Spring.GetGroundHeight
local spIsGUIHidden 		= Spring.IsGUIHidden
local spGetLocalTeamID	 	= Spring.GetLocalTeamID
local spGetActiveCommand 	= Spring.GetActiveCommand
local spGetActiveCmdDesc 	= Spring.GetActiveCmdDesc
local spIsSphereInView  	= Spring.IsSphereInView

local udefTab				= UnitDefs
local weapTab				= WeaponDefs

--functions
local printDebug
local UpdateButtons
local AddButton
local DetectMod
local SetButtonOrigin

local GetButton
local ButtonAllyPressed
local ButtonEnemyPressed
local GetColorsByTypeAndDps
local UnitDetected
local GetColorByDps

local TooHigh = true
local HighPing = false
local FPSCount = Spring.GetFPS()
local FPSLimit = 8
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------


function widget:TextCommand(command)
	--Spring.Echo("DEFRANGE", command, mycommand)
	local mycommand=false --buttonConfig["enabled"]["enemy"][tag] 

	if (string.find(command, "defrange")) then 
		mycommand=true
		local ally='ally'
		local rangetype='ground'
		local enabled=false		
		if (string.find(command, "enemy")) then 
			ally='enemy'
		end
		if (string.find(command, "air")) then 
			rangetype='air'
		elseif  (string.find(command, "nuke")) then 
			rangetype='nuke'
		end
		if (string.find(command, "+")) then 
			enabled=true
		end
		buttonConfig["enabled"][ally][rangetype]=enabled
		refreshRanges = true
		Spring.Echo("Range visibility of "..ally.." "..rangetype.." defenses set to",enabled)
		return true
	end
	
	return false
end


function widget:Initialize()
	WG['defrange'] = buttonConfig
	state["myPlayerID"] = spGetLocalTeamID()
    widgetHandler:RegisterGlobal('SetOpacity_Defense_Range', SetOpacity)
    widgetHandler:RegisterGlobal('DrawManager_defense_range', DrawStatus)

	DetectMod()


	--Recheck units on widget reload
	local myAllyTeam = Spring.GetMyAllyTeamID()
	local units = Spring.GetAllUnits()
	for i=1,#units do
		local unitID = units[i]
		local unitAllyTeam = Spring.GetUnitAllyTeam(unitID)
		UnitDetected(unitID, unitAllyTeam == myAllyTeam)
	end
end

function widget:Shutdown()
	WG.defrange = nil
	if rangeCircleList then glDeleteList(rangeCircleList) end
	widgetHandler:DeregisterGlobal('SetOpacity_Defense_Range')
	widgetHandler:DeregisterGlobal('DrawManager_defense_range')
end

function widget:UnitCreated(unitID, unitDefID)
	UnitDetected(unitID, true, unitDefID)
end

function widget:UnitEnteredLos(unitID)
	UnitDetected(unitID, false)
end

function UnitDetected(unitID, allyTeam, unitDefID)
	if defences[unitID] then return end

	local udef = UnitDefs[unitDefID or spGetUnitDefID(unitID)]
	if not udef or udef.canMove then return end
	local config = currentModConfig.unitList[udef.name]
	if not config or not udef.weapons or #udef.weapons == 0 then return end
	local x, y, z = spGetUnitPosition(unitID)
	if not x then return end
	local foundWeapons = {}
	for i = 1, #udef.weapons do
		local kind = config.weapons[i]
		if kind then
			local weapon = weapTab[udef.weapons[i].weaponDef]
			local range = kind == 3 and weapon.coverageRange or weapon.range
			local dps
			if kind ~= 3 then
				local tag = currentModConfig.armorTags[kind == 2 and "air" or "ground"]
				dps = weapon.damages[Game.armorTypes[tag]] * weapon.salvoSize / weapon.reload
			end
			local color1, color2 = GetColorsByTypeAndDps(dps, kind, not allyTeam)
			foundWeapons[#foundWeapons + 1] = {
				type = kind, range = range, color1 = color1, color2 = color2,
				rangeLines = CalcBallisticCircle(x, y, z, range, weapon),
				-- Only dual-purpose weapons ever draw a second ring.
				rangeLinesEx = kind == 4 and CalcBallisticCircle(x, y, z, range + 3, weapon),
			}
		end
	end
	if #foundWeapons == 0 then return end
	defences[unitID] = { side = allyTeam and "ally" or "enemy", pos = {x, y, z}, weapons = foundWeapons }
	refreshRanges = true
end

function GetColorsByTypeAndDps( dps, type, isEnemy )
	--BEWARE: dps can be nil here! when antinuke for example
 -- get alternative color for weapons ground AND air
	local color1 = nil
	local color2 = nil
	if ( type == 4 ) then -- show combo units with "ground"-colors
		if ( isEnemy ) then	
			color2 = GetColorByDps( dps, true, "air" ) 
		else
			color2 = GetColorByDps( dps, false, "air") 
		end	
	end		
  
  --get standard colors
	if ( type == 1 or type == 4 ) then
	  if ( isEnemy ) then
			color1 = GetColorByDps( dps, true, "ground" ) 
		else
			color1 = GetColorByDps( dps, false, "ground") 
		end	
	elseif ( type == 2 ) then
		if ( isEnemy ) then
			color1 = GetColorByDps( dps, true, "air" ) 
		else
			color1 = GetColorByDps( dps, false, "air") 
		end	
	elseif ( type == 3 ) then
		if ( isEnemy ) then
			color1 = colorConfig["enemy"]["nuke"]
		else
			color1 = colorConfig["ally"]["nuke"]
		end	
	end
	
	return color1, color2
end

--linear interpolates between min and max color
function GetColorByDps( dps, isEnemy, typeStr )
	local color = { 0.0, 0.0, 0.0 }
	local team = "ally"
	if ( isEnemy ) then team = "enemy" end
	
	printDebug("GetColor typeStr : " .. typeStr  .. "Team: " .. team )
	--printDebug( colorConfig[team][typeStr]["min"] )
	local ldps = max( dps, currentModConfig["dps"][typeStr]["min"] )
	ldps = min( ldps, currentModConfig["dps"][typeStr]["max"])

	ldps = ldps - currentModConfig["dps"][typeStr]["min"]
	local factor = ldps / ( currentModConfig["dps"][typeStr]["max"] - currentModConfig["dps"][typeStr]["min"] )
--	printDebug( "Dps: " .. dps .. " Factor: " .. factor .. " ldps: " .. ldps )
	for i=1,3 do
		color[i] =  ( ( ( 1.0 -  factor ) * colorConfig[team][typeStr]["min"][i] ) + ( factor * colorConfig[team][typeStr]["max"][i] ) )
	--	printDebug( "#" .. i .. ":" .. "min: " .. colorConfig[team][typeStr]["min"]["color"][i] .. " max: " .. colorConfig[team][typeStr]["max"]["color"][i] .. " calc: " .. color[i] ) 
	end
	return color
end

-- The opacity provider only broadcasts after a camera height change.
-- Use a visible initial alpha when enabling ranges mid-match.
local darkOpacity = buttonConfig.baseColorEnemy[4]
function SetOpacity(dark)
	if darkOpacity ~= dark then
		darkOpacity = dark
		refreshRanges = true
	end
end

function DrawStatus(toohigh,fps,ping)
    TooHigh = toohigh
    FPSCount = fps
    HighPing = ping
end

function widget:Update()
	if TooHigh or HighPing then
		return
	end
	local timef = spGetGameSeconds()
	local time = floor(timef)

	-- Recheck camera culling and live Options flags at the original rate.
	if timef - updateTimes.line > 0.2 then
		updateTimes.line = timef
		refreshRanges = true
	end

	if time % updateTimes.removeInterval == 0 and time ~= updateTimes.remove then
		updateTimes.remove = time
		for unitID, def in pairs(defences) do
			if not spGetUnitDefID(unitID) then
				local pos = def.pos
				local _, inLos = spGetPositionLosState(pos[1], pos[2], pos[3])
				if inLos then
					defences[unitID] = nil
					refreshRanges = true
				end
			end
		end
	end
end

function DetectMod()
	state["curModID"] = upper(Game.modShortName or "")
	
	if ( modConfig[state["curModID"]] == nil ) then
		spEcho("<DefenseRange> Unsupported Game, shutting down...")
		widgetHandler:RemoveWidget(self)
		return
	end

	currentModConfig = modConfig[state["curModID"]]
	
	--load mod specific color config if existent
	if ( currentModConfig["color"] ~= nil ) then
		colorConfig = currentModConfig["color"]
		printDebug("Game-specfic color configuration loaded")
	end
	
	printDebug( "<DefenseRange> ModName: " .. Game.modName .. " Detected Mod: " .. state["curModID"] )
end

function GetRange2DWeapon( range, yDiff)
	local root1 = range * range - yDiff * yDiff
	if ( root1 < 0 ) then
		return 0
	else
		return sqrt( root1 )
	end
end

function GetRange2DCannon( range, yDiff, projectileSpeed, rangeFactor, myGravity, heightBoostFactor )
	local factor = 0.7071067
	local smoothHeight = 100.0
	local speed2d = projectileSpeed*factor
	local speed2dSq = speed2d*speed2d
	local curGravity = Game.gravity 
	if ( myGravity ~= nil and myGravity ~= 0 ) then
		gravity = myGravity   -- i have never seen a stationary weapon using myGravity tag, so its untested :D
	end
	local gravity = - ( curGravity / 900 ) -- -0.13333333
		
	--printDebug("rangeFactor: " .. rangeFactor)
	--printDebug("ProjSpeed: " .. projectileSpeed)
	if ( heightBoostFactor < 0.0 ) then
		heightBoostFactor = (2.0 - rangeFactor) / sqrt(rangeFactor)
	end
	
	if ( yDiff < -smoothHeight ) then
		yDiff = yDiff * heightBoostFactor
	elseif ( yDiff < 0.0 ) then
		yDiff = yDiff * ( 1.0 + ( heightBoostFactor - 1.0 ) * ( -yDiff)/smoothHeight )
	end
	
	local root1 = speed2dSq + 2 * gravity * yDiff
	if ( root1 < 0.0 ) then
		printDebug("Cann return 0")
		return 0.0
	else

		return rangeFactor * ( speed2dSq + speed2d * sqrt( root1 ) ) / (-gravity)
	end	
end

--hopefully accurate reimplementation of the spring engine's ballistic circle code
function CalcBallisticCircle( x, y, z, range, weaponDef ) 
	local rangeLineStrip = {}
	local slope = 0.0
				
	local rangeFunc = GetRange2DWeapon
	local rangeFactor = 1.0 --used by range2dCannon
	if ( weaponDef.type == "Cannon" ) then
		rangeFunc = GetRange2DCannon
		rangeFactor = range / GetRange2DCannon( range, 0.0, weaponDef.projectilespeed, rangeFactor, nil, weaponDef.heightBoostFactor )
		if ( rangeFactor > 1.0 or rangeFactor <= 0.0 ) then
			rangeFactor = 1.0
		end
	end
	
				
	local yGround = spGetGroundHeight( x,z)
	for i = 1, circleDivs do
		local radians = 2.0 * PI * i / circleDivs
		local rad = range
								
		local sinR = sin( radians )
		local cosR = cos( radians )
					
		local posx = x + sinR * rad
		local posz = z + cosR * rad
		local posy = spGetGroundHeight( posx, posz )

		local heightDiff = ( posy - yGround ) / 2.0							-- maybe y has to be getGroundHeight(x,z) cause y is unit center and not aligned to ground			
					
		rad = rad - heightDiff * slope
		local adjRadius = rangeFunc( range, heightDiff * weaponDef.heightMod, weaponDef.projectilespeed, rangeFactor, nil, weaponDef.heightBoostFactor )
		local adjustment = rad / 2.0
		local yDiff = 0.0
					
		for j = 0, 49 do
			if ( abs( adjRadius - rad ) + yDiff <= 0.01 * rad ) then
				break
			end
						
			if ( adjRadius > rad ) then
				rad = rad + adjustment
			else
				rad = rad - adjustment
				adjustment = adjustment / 2.0
			end
						
			posx = x + ( sinR * rad )
			posz = z + ( cosR * rad )
			local newY = spGetGroundHeight( posx, posz )

			yDiff = abs( posy - newY )
			posy = newY
			posy = max( posy, 0.0 )  --hack
			
			heightDiff = ( posy - yGround ) 																--maybe y has to be Ground(x,z)
			adjRadius = rangeFunc( range, heightDiff * weaponDef.heightMod, weaponDef.projectilespeed, rangeFactor, weaponDef.myGravity, weaponDef.heightBoostFactor )
		end
					
					
		posx = x + ( sinR * adjRadius )
		posz = z + ( cosR * adjRadius )
		posy = spGetGroundHeight( posx, posz ) + 5.0
		posy = max( posy, 0.0 )   --hack
			
		table.insert( rangeLineStrip, { posx, posy, posz } )
	end
			  
	return rangeLineStrip
end

local function BuildVertexList(verts)
	for i = 1, #verts do glVertex(verts[i]) end
end

local visibleLines, visibleColors = {}, {}
local compiledOpacity
local function DrawRanges()
	glDepthTest(true)
	glLineWidth(1)
	for i = 1, #visibleLines do
		local color = visibleColors[i]
		glColor(color[1], color[2], color[3], darkOpacity)
		glBeginEnd(GL_LINE_LOOP, BuildVertexList, visibleLines[i])
	end
	glDepthTest(false)
	glColor(1, 1, 1, 1)
end

-- Compare the immutable ring geometry by reference before compiling a new list.
local function UpdateCircleList()
	local count = 0
	local changed = compiledOpacity ~= darkOpacity
	local function add(lines, color)
		count = count + 1
		if visibleLines[count] ~= lines or visibleColors[count] ~= color then
			visibleLines[count], visibleColors[count] = lines, color
			changed = true
		end
	end

	for _, def in pairs(defences) do
		local flags, pos = buttonConfig.enabled[def.side], def.pos
		for _, weapon in ipairs(def.weapons) do
			local kind = weapon.type
			local ground = (kind == 1 or kind == 4) and flags.ground
			local air = (kind == 2 or kind == 4) and flags.air
			if (ground or air or (kind == 3 and flags.nuke))
				and spIsSphereInView(pos[1], pos[2], pos[3], weapon.range) then
				add(weapon.rangeLines, (kind == 4 and not ground) and weapon.color2 or weapon.color1)
				if ground and air then add(weapon.rangeLinesEx, weapon.color2) end
			end
		end
	end
	for i = #visibleLines, count + 1, -1 do
		visibleLines[i], visibleColors[i] = nil, nil
		changed = true
	end
	if not changed then return end
	if rangeCircleList then glDeleteList(rangeCircleList) end
	rangeCircleList = count > 0 and glCreateList(DrawRanges) or nil
	compiledOpacity = darkOpacity
end

function widget:DrawWorld()
	if spIsGUIHidden() or HighPing then return end
	-- Batch all additions and removals since the last visible draw.
	if refreshRanges then
		UpdateCircleList()
		refreshRanges = false
	end
	if rangeCircleList then glCallList(rangeCircleList) end
end

function printDebug( value )
	if ( debug ) then
		if ( type( value ) == "boolean" ) then
			if ( value == true ) then spEcho( "true" )
				else spEcho("false") end
		elseif ( type(value ) == "table" ) then
			spEcho("Dumping table:")
			for key,val in pairs(value) do 
				spEcho(key,val) 
			end
		else
			spEcho( value )
		end
	end
end

--SAVE / LOAD CONFIG FILE
function widget:GetConfigData()
	local data = {}
	data["buttons"] = buttonConfig["enabled"]
	return data
end

function widget:SetConfigData(data) 
	printDebug("Loading config...")
	if (data ~= nil) then
		if ( data["buttons"] ~= nil ) then
			buttonConfig["enabled"] = data["buttons"]
			printDebug("enabled config found...")
		end
	end
end
--END OF SAFE CONFIG FILE