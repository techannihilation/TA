local versionNumber = "1.5"

function widget:GetInfo()
	return {
		name      = "Easy Facing",
		desc      = "[v" .. string.format("%s", versionNumber ) .. "] Enables changing building facing by holding left mouse button. Hold the middle mouse button to change facing while queueing.",
		author    = "very_bad_soldier",
		date      = "2009.08.10",
		license   = "GNU GPL v2",
		layer     = 0,
		enabled   = true
	}
end

--1.1 Tweaks by Pako, big thx!

-- CONFIGURATION
local sens = 80
local drawForAll = false
local inDrag = false
local mouseDeltaX, mouseDeltaY = 0, 0
local originX, originY
local spGetActiveCommand = Spring.GetActiveCommand
local spGetCameraVectors = Spring.GetCameraVectors
local spGetMouseState = Spring.GetMouseState
local spGetBuildFacing = Spring.GetBuildFacing
local atan2, pi, sqrt = math.atan2, math.pi, math.sqrt

function widget:PlayerChanged()
	if Spring.GetSpectatingState() and (Spring.IsReplay() or Spring.GetGameFrame() > 0) then
		widgetHandler:RemoveWidget(self)
	end
end

widget.Initialize = widget.PlayerChanged

function widget:GameStart()
	if Spring.GetSpectatingState() then widgetHandler:RemoveWidget(self) end
end

local function mouseAngle(x, y)
	local length = sqrt(x*x + y*y)
	local radians = pi/2 - atan2(y / length, x / length)
	return (360 * radians / (2 * pi)) % 360
end

local function getFacingByMouseDelta(dx, dy)
	if dx*dx + dy*dy < sens*sens then return end
	local right = spGetCameraVectors().right
	-- Keep the original direction thresholds, including the 280 degree split.
	local angle = (mouseAngle(dx, dy) + (mouseAngle(right[1], -right[3]) - 90) % 360) % 360
	if angle >= 280 or angle < 45 then return 2 end
	if angle < 135 then return 1 end
	if angle < 225 then return 0 end
	return 3
end

function widget:Update()
	local _, _, cmdType = spGetActiveCommand()
	if cmdType ~= CMDTYPE.ICON_BUILDING then
		inDrag = false
		return
	end
	local mx, my, left, middle = spGetMouseState()
	if not (left and middle) then
		inDrag = false
		return
	end
	if not inDrag then
		originX, originY = mx, my
		mouseDeltaX, mouseDeltaY = 0, 0
		inDrag = true
		return
	end
	if mx == originX and my == originY then return end
	mouseDeltaX = mouseDeltaX + (mx - originX)
	mouseDeltaY = mouseDeltaY + (my - originY)
	local facing = getFacingByMouseDelta(mouseDeltaX, mouseDeltaY)
	if facing then
		mouseDeltaX, mouseDeltaY = 0, 0
		if facing ~= spGetBuildFacing() then Spring.SetBuildFacing(facing) end
	end
	Spring.WarpMouse(originX, originY)
end

local function drawArrow()
	gl.Vertex(0, 0, -23)
	gl.Vertex(0, 0, 23)
	gl.Vertex(15, 0, 0)
end

local offsetX, offsetZ = {0, 1, 0, -1}, {1, 0, -1, 0}

function widget:DrawWorld()
	local _, cmdID, cmdType = spGetActiveCommand()
	if cmdType ~= CMDTYPE.ICON_BUILDING then return end
	local def = UnitDefs[-cmdID]
	if not def or (not drawForAll and (not def.isFactory or #def.buildOptions == 0)) then return end

	-- Shift queues a building at the drag origin while its facing changes.
	local mx, my = spGetMouseState()
	if inDrag and select(4, Spring.GetModKeyState()) then
		mx, my = originX, originY
	end
	local _, coords = Spring.TraceScreenRay(mx, my, true, true)
	if not coords then return end
	local x, y, z = Spring.Pos2BuildPos(-cmdID, coords[1], coords[2], coords[3])
	local facing = spGetBuildFacing()
	local distance = def.zsize * 4
	gl.LineWidth(1)
	gl.Color(0, 1, 0, 0.45)
	gl.PushMatrix()
	gl.Translate(x + offsetX[facing+1] * distance, y, z + offsetZ[facing+1] * distance)
	gl.Rotate((3 + facing) * 90, 0, 1, 0)
	gl.Scale(distance / 70, 1, distance / 70)
	gl.BeginEnd(GL.TRIANGLES, drawArrow)
	gl.PopMatrix()
	gl.Color(1, 1, 1, 1)
end
