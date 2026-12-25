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
local GetMetalAmount = Spring.GetMetalAmount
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
local strFind = string.find
local strFormat = string.format

------------------------------------------------
--vars
------------------------------------------------

local defaultDefID = UnitDefNames.armmex.id
local centerX, centerZ, lastUnitDefID, refreshAt
local extraction = 0

local TEXT_CORRECT_Y = 1.25
local cell = Game.metalMapSquareSize
local radius = Game.extractorRadius
local width, height = Spring.GetMetalMapSize()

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

-- The tooltip follows the same grid, facing and snap as the build order.
-- Refresh even under a stationary cursor when a map adds or moves metal.
local function UpdateExtraction(defID, coords, placing)
	local place = placing and WG.techa_mex_snap or Spring.Pos2BuildPos
	local x, _, z = place(defID, coords[1], coords[2], coords[3], Spring.GetBuildFacing())
	local now = Spring.GetDrawSeconds()
	if lastUnitDefID == defID and centerX == x and centerZ == z and now < refreshAt then return end
	centerX, centerZ, lastUnitDefID, refreshAt = x, z, defID, now + 0.1

	local result = 0
	local left, right = max(0, floor((x-radius)/cell)), min(width-1, floor((x+radius)/cell))
	local top, bottom = max(0, floor((z-radius)/cell)), min(height-1, floor((z+radius)/cell))
	for cz = top, bottom do
		local dz = (cz + 0.5) * cell - z
		for cx = left, right do
			local dx = (cx + 0.5) * cell - x
			if dx*dx + dz*dz < radius*radius then
				result = result + GetMetalAmount(cx, cz)
			end
		end
	end
	extraction = result * UnitDefs[defID].extractsMetal
end

function widget:DrawWorld()
	-- Initial Queue already draws the model and its extraction circle.
	if GetGameFrame() > 0 or WG.PreGameCommand or GetMapDrawMode() ~= "metal" then return end
	local mx, my = GetMouseState()
	if WG.IsAboveStartPanel and WG.IsAboveStartPanel(mx,my) then return end
	local _, coords = TraceScreenRay(mx, my, true, true)
	if not coords then return end

	UpdateExtraction(defaultDefID, coords, false)
	glLineWidth(1)
	glColor(1, 0, 0, 0.5)
	glDrawGroundCircle(centerX, 0, centerZ, radius, 32)
	glPushMatrix()
	glColor(1, 1, 1, 0.25)
	glTranslate(centerX, coords[2], centerZ)
	glUnitShape(defaultDefID, Spring.GetMyTeamID(), false, true, false)
	glPopMatrix()
	glColor(1, 1, 1, 1)
end

function widget:DrawScreen()
	local cmd
	if GetGameFrame() < 1 then
		cmd = WG.PreGameCommand and WG.PreGameCommand.cmdID
		if not cmd and GetMapDrawMode() ~= "metal" then return end
	else
		local _, active = GetActiveCommand()
		if not active then return end
		cmd = active
	end
	local defID = cmd and -cmd or defaultDefID
	if not UnitDefs[defID] or UnitDefs[defID].extractsMetal <= 0 then return end

	local mx, my = GetMouseState()
	if WG.IsAboveStartPanel and WG.IsAboveStartPanel(mx,my) then return end
	local _, coords = TraceScreenRay(mx, my, true, true)
	if not coords then return end

	UpdateExtraction(defID, coords, cmd ~= nil)
	DrawTextWithBackground("\255\255\255\255Metal extraction: " .. strFormat("%.2f", extraction), mx, my, textSize, "do")
	glColor(1, 1, 1, 1)
end
