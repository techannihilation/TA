local versionNumber = "v1.92"

function widget:GetInfo()
	return {
		name = "Prospector",
		desc = versionNumber .. " Tooltip for amount of metal extracted when placing metal extractors.",
		author = "Evil4Zerggin",
		date = "9 January 2009",
		license = "GNU LGPL, v2.1 or later",
		layer = 1,
		enabled = true
	}
end

local textSize = 16

------------------------------------------------
--speedups
------------------------------------------------
local GetActiveCommand = Spring.GetActiveCommand
local GetMouseState = Spring.GetMouseState
local TraceScreenRay = Spring.TraceScreenRay
local GetGroundInfo = Spring.GetGroundInfo
local GetGameFrame = Spring.GetGameFrame
local GetMapDrawMode = Spring.GetMapDrawMode

local glLineWidth = gl.LineWidth
local glColor = gl.Color
local glRect = gl.Rect
local glText = gl.Text
local glGetTextWidth = gl.GetTextWidth
local glPolygonMode = gl.PolygonMode
local glDrawGroundCircle = gl.DrawGroundCircle
local glUnitShape = gl.UnitShape

local glPopMatrix = gl.PopMatrix
local glPushMatrix = gl.PushMatrix
local glTranslate = gl.Translate

local GL_FRONT_AND_BACK = GL.FRONT_AND_BACK
local GL_FILL = GL.FILL

local floor = math.floor
local min, max = math.min, math.max
local sqrt = math.sqrt
local strFind = string.find
local strFormat = string.format

------------------------------------------------
--vars
------------------------------------------------

--unitDefID = {extractsMetal, extractSquare, oddX, oddZ}
local mexDefInfos = {}
local defaultDefID

local centerX, centerZ
local extraction = 0
local lastUnitDefID

local TEXT_CORRECT_Y = 1.25

local myTeamID
local METAL_MAP_SQUARE_SIZE = 16
local MEX_RADIUS = Game.extractorRadius
local MAP_SIZE_X = Game.mapSizeX
local MAP_SIZE_X_SCALED = MAP_SIZE_X / METAL_MAP_SQUARE_SIZE
local MAP_SIZE_Z = Game.mapSizeZ
local MAP_SIZE_Z_SCALED = MAP_SIZE_Z / METAL_MAP_SQUARE_SIZE

------------------------------------------------
--H4X
------------------------------------------------
local once
local vsx, vsy

------------------------------------------------
--helpers
------------------------------------------------

local function DrawTextWithBackground(text, x, y, size, opt)
	local width = (glGetTextWidth(text) * size) + 8
	glPolygonMode(GL_FRONT_AND_BACK, GL_FILL)
	
	glColor(0.25, 0.25, 0.25, 0.75)
	if (opt) then
		if (strFind(opt, "r")) then
			glRect(x, y, x - width, y + size * TEXT_CORRECT_Y)
		elseif (strFind(opt, "c")) then
			glRect(x + width * 0.5, y, x - width * 0.5, y + size * TEXT_CORRECT_Y)
		else
			glRect(x, y, x + width, y + size * TEXT_CORRECT_Y)
		end
	else
		glRect(x, y, x + width, y + size * TEXT_CORRECT_Y)
	end
	
	glColor(1, 1, 1, 0.85)
	
	glText(text, x+4, y, size, opt)
	
end

local function SetupMexDefInfos() 
	local minExtractsMetal
	
	local armMexDef = UnitDefNames["armmex"]
	
	if armMexDef and armMexDef.extractsMetal > 0 then
		defaultDefID = UnitDefNames["armmex"].id
		minExtractsMetal = 0
	end
	
	for unitDefID = 1,#UnitDefs do
		local unitDef = UnitDefs[unitDefID]
		local extractsMetal = unitDef.extractsMetal
		if (extractsMetal > 0) then
			mexDefInfos[unitDefID] = {}
			mexDefInfos[unitDefID][1] = extractsMetal
			--mexDefInfos[unitDefID][2] = unitDef.extractSquare
			if (unitDef.xsize % 4 == 2) then
				mexDefInfos[unitDefID][3] = true
			end
			if (unitDef.zsize % 4 == 2) then
				mexDefInfos[unitDefID][4] = true
			end
			if not minExtractsMetal or extractsMetal < minExtractsMetal then
				defaultDefID = unitDefID
				minExtractsMetal = extractsMetal
			end
		end
	end
	
end

local lastKnownCells
local function cellMetal(known, i, j, cx, cz)
	if known then return known[j * MAP_SIZE_X_SCALED + i] or 0 end
	local _, _, metal = GetGroundInfo(cx, cz)
	return metal
end

local function IntegrateMetal(mexDefInfo, x, z, forceUpdate)
	local newCenterX, newCenterZ
	
	if (mexDefInfo[3]) then
		newCenterX = (floor( x / METAL_MAP_SQUARE_SIZE) + 0.5) * METAL_MAP_SQUARE_SIZE
	else
		newCenterX = floor( x / METAL_MAP_SQUARE_SIZE + 0.5) * METAL_MAP_SQUARE_SIZE
	end
	
	if (mexDefInfo[4]) then
		newCenterZ = (floor( z / METAL_MAP_SQUARE_SIZE) + 0.5) * METAL_MAP_SQUARE_SIZE
	else
		newCenterZ = floor( z / METAL_MAP_SQUARE_SIZE + 0.5) * METAL_MAP_SQUARE_SIZE
	end
	
	local known = WG.knownMetalCells
	if (centerX == newCenterX and centerZ == newCenterZ and not forceUpdate
		and lastKnownCells == known) then return end
	lastKnownCells = known
	
	centerX = newCenterX
	centerZ = newCenterZ
	
	local startX = floor((centerX - MEX_RADIUS) / METAL_MAP_SQUARE_SIZE)
	local startZ = floor((centerZ - MEX_RADIUS) / METAL_MAP_SQUARE_SIZE)
	local endX = floor((centerX + MEX_RADIUS) / METAL_MAP_SQUARE_SIZE)
	local endZ = floor((centerZ + MEX_RADIUS) / METAL_MAP_SQUARE_SIZE)
	startX, startZ = max(startX, 0), max(startZ, 0)
	endX, endZ = min(endX, MAP_SIZE_X_SCALED - 1), min(endZ, MAP_SIZE_Z_SCALED - 1)
	
	local mult = mexDefInfo[1]
	local square = mexDefInfo[2]
	local result = 0
	
	if (square) then
		for i = startX, endX do
			for j = startZ, endZ do
				local cx, cz = (i + 0.5) * METAL_MAP_SQUARE_SIZE, (j + 0.5) * METAL_MAP_SQUARE_SIZE
				result = result + cellMetal(known, i, j, cx, cz)
			end
		end
	else
		for i = startX, endX do
			for j = startZ, endZ do
				local cx, cz = (i + 0.5) * METAL_MAP_SQUARE_SIZE, (j + 0.5) * METAL_MAP_SQUARE_SIZE
				local dx, dz = cx - centerX, cz - centerZ
				local dist = sqrt(dx * dx + dz * dz)
				
				if (dist < MEX_RADIUS) then
					result = result + cellMetal(known, i, j, cx, cz)
				end
			end
		end
	end
	
	extraction = result * mult
end

------------------------------------------------
--callins
------------------------------------------------

function widget:Initialize()
	SetupMexDefInfos() 
	myTeamID = Spring.GetMyTeamID()
  once = true
end

function widget:DrawWorld()
	local drawMode = GetMapDrawMode()
	if GetGameFrame() < 1 and not WG.InitialQueueMexID and defaultDefID and drawMode == "metal" then
		local mx, my = GetMouseState()
		if WG.IsAboveStartPanel and WG.IsAboveStartPanel(mx,my) then return end
		local _, coords = TraceScreenRay(mx, my, true, true)
		
		if not coords then return end
		
		if WG.Fog and not WG.Fog.CanBuild(defaultDefID, coords[1], coords[3], Spring.GetBuildFacing()) then return end
		IntegrateMetal(mexDefInfos[defaultDefID], coords[1], coords[3], false)
		
		glLineWidth(1)
		glColor(1, 0, 0, 0.5)
		glDrawGroundCircle(centerX, 0, centerZ, MEX_RADIUS, 32)
		if defaultDefID then
			glPushMatrix()
				glColor(1, 1, 1, 0.25)
				glTranslate(centerX, coords[2], centerZ)
				glUnitShape(defaultDefID, myTeamID, false, true , false)
			glPopMatrix()
		end
		glColor(1, 1, 1, 1)
	end
end

function widget:DrawScreen()
  if (once) then
		local viewSizeX, viewSizeY = widgetHandler:GetViewSizes()
		widget:ViewResize(viewSizeX, viewSizeY)
		once = false
	end
	
	local unitDefID
	if GetGameFrame() < 1 then
		unitDefID = WG.InitialQueueMexID
		if not unitDefID and GetMapDrawMode() ~= "metal" then return end
	else
		local _, cmdID = GetActiveCommand()
		if not cmdID then return end
		unitDefID = -cmdID
	end
	local mexDefInfo = mexDefInfos[unitDefID or defaultDefID]
	if not mexDefInfo then return end

	local mx, my = GetMouseState()
	if WG.IsAboveStartPanel and WG.IsAboveStartPanel(mx,my) then return end
	local _, coords = TraceScreenRay(mx, my, true, true)
	if not coords then return end

	-- Report the actual build location, including two deposits covered by one mex.
	local income
	if unitDefID and WG.SnapMexPosition then
		local facing = Spring.GetBuildFacing()
		local x, _, z = Spring.Pos2BuildPos(unitDefID, coords[1], coords[2], coords[3], facing)
		income = select(2, WG.SnapMexPosition(unitDefID, x, z, facing))
	end
	if not income then
		if WG.Fog and not WG.Fog.CanBuild(unitDefID or defaultDefID, coords[1], coords[3], Spring.GetBuildFacing()) then return end
		IntegrateMetal(mexDefInfo, coords[1], coords[3], unitDefID ~= lastUnitDefID)
		lastUnitDefID = unitDefID
		income = extraction
	end
	DrawTextWithBackground("\255\255\255\255Metal extraction: " .. strFormat("%.2f", income), mx, my, textSize, "do")
	glColor(1, 1, 1, 1)
end

function widget:ViewResize(viewSizeX, viewSizeY)
	vsx = viewSizeX
	vsy = viewSizeY
end
