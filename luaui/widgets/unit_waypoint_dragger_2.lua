local sprGetGameSeconds      = Spring.GetGameSeconds
local sprGetSelectedUnits    = Spring.GetSelectedUnits
local sprGetUnitCommands     = Spring.GetUnitCommands
local sprGetMouseState       = Spring.GetMouseState
local sprGetModKeyState      = Spring.GetModKeyState
local sprGiveOrderToUnit     = Spring.GiveOrderToUnit

local sprWorldToScreenCoords = Spring.WorldToScreenCoords
local sprTraceScreenRay      = Spring.TraceScreenRay

local floor = math.floor

local glVertex           = gl.Vertex
local glBeginEnd         = gl.BeginEnd
local glColor            = gl.Color
local glLineStipple      = gl.LineStipple
local glDrawGroundCircle = gl.DrawGroundCircle

local glPushMatrix       = gl.PushMatrix
local glRotate           = gl.Rotate
local glTranslate        = gl.Translate
local glUnitShape        = gl.UnitShape
local glPopMatrix        = gl.PopMatrix

local CMD_FORCE_MOVE = VFS.Include("LuaRules/Configs/customcmds.lua", nil, VFS.GAME).FORCE_MOVE
local cmdColorsTbl = {
	[CMD_FORCE_MOVE]   = {0.5, 0.1, 0.8, 0.55},
	[CMD.MOVE]         = {0.5, 1.0, 0.5, 0.55},
	[CMD.PATROL]       = {0.3, 0.3, 1.0, 0.55},
	[CMD.RECLAIM]      = {1.0, 0.2, 1.0, 0.55},
	[CMD.REPAIR]       = {0.3, 1.0, 1.0, 0.55},
	[CMD.ATTACK]       = {1.0, 0.2, 0.2, 0.55},
	[CMD.AREA_ATTACK]  = {1.0, 0.2, 0.2, 0.55},
	[CMD.FIGHT]        = {0.5, 0.5, 1.0, 0.55},
	[CMD.LOAD_UNITS]   = {0.3, 1.0, 1.0, 0.55},
	[CMD.UNLOAD_UNITS] = {1.0, 1.0, 0.0, 0.55},
	[CMD.RESURRECT]    = {0.2, 0.6, 1.0, 0.55},
}

local wayPtSelDist = 15
local wayPtSelDistSqr = wayPtSelDist * wayPtSelDist
local selWayPtsTbl = {}

function widget:GetInfo()
	return {
		name      = "Waypoint Dragger",
		desc      = "Enables Waypoint Dragging",
		author    = "Kloot",
		date      = "Aug. 8, 2007 [updated Aug. 14, 2009]",
		license   = "GNU GPL v2",
		layer     = 5,
		enabled   = true
	}
end

function widget:Initialize()
	if Spring.IsReplay() or Spring.GetGameFrame() > 0 then
	    widget:PlayerChanged()
  	end
end

function widget:PlayerChanged(playerID)
	if Spring.GetSpectatingState() and Spring.GetGameFrame() > 0 then
		widgetHandler:RemoveWidget(self)
	end
end

function widget:GameStart()
	widget:PlayerChanged()
end

function widget:Shutdown()
end

local function GetCommandColor(cmdID)
	if (cmdColorsTbl[cmdID] ~= nil) then
		return cmdColorsTbl[cmdID][1], cmdColorsTbl[cmdID][2], cmdColorsTbl[cmdID][3], cmdColorsTbl[cmdID][4]
	end

	return 1.0, 1.0, 1.0, 1.0
end

local function GetMouseWorldCoors(mx, my)
	local kind, pos = sprTraceScreenRay(mx, my, true, true)
	if kind == "ground" and pos and pos[3] then
		return pos
	end
end

local function GetSqDist2D(x, y, p, q)
	local dx = x - p
	local dy = y - q
	return (dx * dx + dy * dy)
end

local function GetCommandWorldPosition(cmd)
	local cmdID   = cmd.id
	local cmdPars = cmd.params

	if cmdID == CMD.MOVE or cmdID == CMD_FORCE_MOVE then
		return cmdPars[1], cmdPars[2], cmdPars[3], 0
	end
	if (cmdID == CMD.PATROL) then
		return cmdPars[1], cmdPars[2], cmdPars[3], 0
	end


	if (cmdID == CMD.RECLAIM) then
		if (#cmdPars >= 4) then
			return cmdPars[1], cmdPars[2], cmdPars[3], cmdPars[4]
		end
	end
	if (cmdID == CMD.REPAIR) then
		if (#cmdPars >= 4) then
			return cmdPars[1], cmdPars[2], cmdPars[3], cmdPars[4]
		end
	end
	if (cmdID == CMD.RESURRECT) then
		if (#cmdPars >= 4) then
			return cmdPars[1], cmdPars[2], cmdPars[3], cmdPars[4]
		end
	end

	if (cmdID == CMD.LOAD_UNITS) then
		if (#cmdPars >= 4) then
			return cmdPars[1], cmdPars[2], cmdPars[3], cmdPars[4]
		end
	end
	if (cmdID == CMD.UNLOAD_UNITS) then
		if (#cmdPars >= 4) then
			return cmdPars[1], cmdPars[2], cmdPars[3], cmdPars[4]
		end
	end

	if (cmdID == CMD.AREA_ATTACK) then
		if (#cmdPars >= 4) then
			return cmdPars[1], cmdPars[2], cmdPars[3], cmdPars[4]
		end
	end

	if (cmdID == CMD.ATTACK) then
		if (#cmdPars >= 3) then
			return cmdPars[1], cmdPars[2], cmdPars[3], 0
		end
	end
	if (cmdID == CMD.FIGHT) then
		return cmdPars[1], cmdPars[2], cmdPars[3], 0
	end

	return nil, nil, nil, nil
end

local function GetWayPointsNearCursor(wpTbl, mx, my)
	local selUnitsTbl = sprGetSelectedUnits()
	local numSelWayPts = 0

	if (selUnitsTbl == nil or #selUnitsTbl == 0) then
		return numSelWayPts
	end
	
	for i = 1, #selUnitsTbl do
		local unitID = selUnitsTbl[i]
		local commands = sprGetUnitCommands(unitID, -1) or {}
		for cmdNum = 1, #commands do
			local curCmd      = commands[cmdNum    ]
			if cmdColorsTbl[curCmd.id] then
				local nxtCmd      = commands[cmdNum + 1]
				local x, y, z, fr = GetCommandWorldPosition(curCmd)
				if x then
					local p, q  = sprWorldToScreenCoords(x, y, z)
					if (GetSqDist2D(mx,my,p,q) < wayPtSelDistSqr) then
						-- save the tag of the next command
						local wpLink = (nxtCmd and nxtCmd.tag) or nil
						local wpData = {x, y, z, fr, wpLink, curCmd, unitID}
						local wpKey  = tostring(unitID) .. "-" .. tostring(curCmd.tag)

						wpTbl[wpKey] = wpData
						numSelWayPts = numSelWayPts + 1
					end
				end
			end
		end
	end

	return numSelWayPts
end

local function MoveWayPoints(wpTbl, mx, my, finalize)
	local cursorWorldCoors = GetMouseWorldCoors(mx, my)

	if (cursorWorldCoors ~= nil) then
		local wpTblTmp = {}
		local cx, cy, cz = cursorWorldCoors[1], cursorWorldCoors[2], cursorWorldCoors[3]
		local alt, ctrl, _, _ = sprGetModKeyState()

		if (ctrl) then
			-- merge waypoints that are currently near
			-- the cursor with those that were near it
			-- at the time of the MousePress event
			GetWayPointsNearCursor(wpTblTmp, mx, my)

			for wpKey, wpData in pairs(wpTblTmp) do
				wpTbl[wpKey] = wpData
			end
		end

		for wpKey, wpData in pairs(wpTbl) do
			-- facing for build orders,
			-- radius for area orders
			local cmdFacRad = wpData[4]
			local cmdLink   = wpData[5]
			local cmdID     = wpData[6].id
			local cmdPars   = wpData[6].params
			local cmdTag    = wpData[6].tag
			local cmdUnitID = wpData[7]

			if (finalize) then
				if (cmdLink == nil) then
					cmdLink = cmdTag
				end

				if (cmdFacRad > 0) then
					-- sprGiveOrderToUnit(cmdUnitID, CMD.INSERT, {cmdNum, cmdID, 0, cx, cy, cz, cmdFacRad}, {"alt"})
					sprGiveOrderToUnit(cmdUnitID, CMD.INSERT, {cmdLink, cmdID, 0, cx, cy, cz, cmdFacRad}, {""})
				else
					-- sprGiveOrderToUnit(cmdUnitID, CMD.INSERT, {cmdNum, cmdID, 0, cx, cy, cz}, {"alt"})
					sprGiveOrderToUnit(cmdUnitID, CMD.INSERT, {cmdLink, cmdID, 0, cx, cy, cz}, {""})
				end

				if (not alt) then
					sprGiveOrderToUnit(cmdUnitID, CMD.REMOVE, {cmdTag}, {""})
				end
			else
				wpData[1] = cx
				wpData[2] = cy
				wpData[3] = cz
			end
		end
	end

	if (finalize) then
		for wpKey, _ in pairs(wpTbl) do
			selWayPtsTbl[wpKey] = nil
		end
	end
end

local function UpdateWayPoints(wpTbl)
	if not next(wpTbl) then return end
	local _, _, _, shift = sprGetModKeyState()
	local queues = {}
	for wpKey, wpData in pairs(wpTbl) do
		local unitID, tag = wpData[7], wpData[6].tag
		local valid = false
		if shift then
			-- A drag can include several commands from the same unit.
			local commands = queues[unitID]
			if not commands then
				commands = sprGetUnitCommands(unitID, -1) or {}
				queues[unitID] = commands
			end
			for i = 1, #commands do
				if commands[i].tag == tag then
					valid = true
					break
				end
			end
		end
		if not valid then wpTbl[wpKey] = nil end
	end
end

function widget:MousePress(mx, my, mb)
	-- decide whether to steal this press from the engine
	-- so that we get the subsequent MouseMove() call-ins
	--
	-- we do this when the following conditions are true:
	--   1. we have at least one unit selected
	--   2. we have the shift key pressed
	--   3. we pressed the LEFT mouse button (otherwise shift-move orders would break)
	--   4. our mouse cursor is within "grabbing" radius of (at least)
	--      one waypoint of at least one of the units we have selected
	--
	if mb ~= 1 then return false end
	local _, _, _, shift = sprGetModKeyState()
	return shift and GetWayPointsNearCursor(selWayPtsTbl, mx, my) > 0
end

function widget:MouseMove(mx, my, mdx, mdy, mb)
	MoveWayPoints(selWayPtsTbl, mx, my, false)
	return false
end

function widget:MouseRelease(mx, my, mb)
	MoveWayPoints(selWayPtsTbl, mx, my, true)
	return false
end



function widget:Update(_)
	-- remove waypoints that units have
	-- "passed" in some sense since the
	-- MousePress event was received
	UpdateWayPoints(selWayPtsTbl)
end

function widget:DrawWorld()
	if not next(selWayPtsTbl) then return end
	local mx, my = sprGetMouseState()
	local _, _, _, shift = sprGetModKeyState()

	if (not shift) then
		return
	end
	for _, wpData in pairs(selWayPtsTbl) do
		local cmd           = wpData[6]
		local nx, ny, nz    = wpData[1], wpData[2], wpData[3]
		local ox, oy, oz, _ = GetCommandWorldPosition(cmd)
		local p, q          = sprWorldToScreenCoords(ox, oy, oz)
		local d             = GetSqDist2D(mx, my, p, q)
		local r, g, b, a    = GetCommandColor(cmd.id)

		glColor(r, g, b, a)

		if (d > (wayPtSelDist * wayPtSelDist)) then
			glDrawGroundCircle(ox, oy, oz, 13, 16)
		end

		local pattern = (65536 - 775)
		local offset = floor((sprGetGameSeconds() * 16) % 16)

		glLineStipple(2, pattern, -offset)
		glBeginEnd(GL.LINES,
			function()
				glVertex(ox, oy, oz)
				glVertex(nx, ny, nz)
			end
		)
		glLineStipple(false)
	end

	glColor(1.0, 1.0, 1.0, 1.0)
end
