
function widget:GetInfo()
	return {
		name      = "Mex Snap",
		desc      = "Maximizes metal yield around the nearest deposit",
		author    = "Niobium",
		version   = "v1.2",
		date      = "November 2010",
		license   = "GNU GPL, v2 or later",
		layer     = 0,
		enabled   = true,
		handler   = true
	}
end

------------------------------------------------------------
-- Blacklist
------------------------------------------------------------
local mapBlackList = {
						"Brazillian_Battlefield_Remake_V2",
						"Techno Lands Final v4.0",
						"Techno Lands Final v4.5",
						"Techno Lands Final v5.0",
					 }

------------------------------------------------------------
-- Speedups
------------------------------------------------------------
local spGetActiveCommand = Spring.GetActiveCommand
local spGetMouseState = Spring.GetMouseState
local spTraceScreenRay = Spring.TraceScreenRay

local mexDepth = {}
for uDefID, uDef in pairs(UnitDefs) do
	if uDef.extractsMetal > 0 then
		mexDepth[uDefID] = uDef.extractsMetal
	end
end

------------------------------------------------------------
-- Functions
------------------------------------------------------------
local function GetClosestMetalSpot(x, z)
	local bestSpot
	local bestDist = math.huge
	local metalSpots = WG.GetMetalSpots and WG.GetMetalSpots()
	if not metalSpots then return end
	for i = 1, #metalSpots do
		local spot = metalSpots[i]
		local dx, dz = x - spot.x, z - spot.z
		local dist = dx*dx + dz*dz
		if dist < bestDist then
			bestSpot = spot
			bestDist = dist
		end
	end
	if WG.Fog and bestDist > Game.extractorRadius^2 then return end
	return bestSpot
end

local radius = Game.extractorRadius
local radiusSq = radius * radius
local cellSize = Game.metalMapSquareSize
local spGetMetalAmount = Spring.GetMetalAmount
local spTestBuildOrder = Spring.TestBuildOrder

-- All candidates cover the entire target. Only cells within two radii
-- of it can contribute additional metal, even on maps with many deposits.
local function NearbyMetal(spot, known)
	local cells = {}
	local reach = 2 * radius
	local width = Game.mapSizeX / cellSize
	local xMin = math.max(0, math.floor((spot.maxX - reach) / cellSize))
	local xMax = math.min(Game.mapSizeX / cellSize - 1, math.floor((spot.minX + reach) / cellSize))
	local zMin = math.max(0, math.floor((spot.maxZ - reach) / cellSize))
	local zMax = math.min(Game.mapSizeZ / cellSize - 1, math.floor((spot.minZ + reach) / cellSize))
	for cz = zMin, zMax do
		for cx = xMin, xMax do
			local amount
			if known then
				-- Missing cells in a scouting map are unknown, even beside a known spot.
				amount = known[cz * width + cx] or 0
			else
				amount = spGetMetalAmount(cx, cz)
			end
			if amount > 0 then
				cells[#cells + 1] = {(cx + 0.5) * cellSize, (cz + 0.5) * cellSize, amount}
			end
		end
	end

	return cells
end

-- Subtract existing extraction only where a known, working mex covers a cell.
-- A deeper extractor can still collect the difference.
local function UpdateYields(spot, positions, cells, depth)
	local units = Spring.GetUnitsInCylinder(spot.x, spot.z, 3 * radius, Spring.ALLY_UNITS)
	for i = 1, #units do
		local id = units[i]
		local used = mexDepth[Spring.GetUnitDefID(id)]
		if used and (Spring.GetUnitMetalExtraction(id) or 0) > 0 then
			local x, _, z = Spring.GetUnitPosition(id)
			for j = 1, #cells do
				local cell = cells[j]
				local dx, dz = x - cell[1], z - cell[2]
				if dx*dx + dz*dz < radiusSq then
					cell.used = math.max(cell.used or 0, used)
				end
			end
		end
	end

	local changed = false
	for i = 1, #cells do
		local cell = cells[i]
		local available = cell[3] * math.max(0, depth - (cell.used or 0))
		if available ~= cell.income then changed = true end
		cell.income, cell.used = available, nil
	end
	if not changed then return end

	-- Recoil includes a cell only if its center is strictly inside the circle.
	for i = 1, #positions do
		local pos, total = positions[i], 0
		for j = 1, #cells do
			local cell = cells[j]
			local dx, dz = pos[1] - cell[1], pos[3] - cell[2]
			if dx*dx + dz*dz < radiusSq then total = total + cell.income end
		end
		pos.income = total
	end
	table.sort(positions, function(a, b) return a.income > b.income end)
end

-- The map can replace its known cells while the nearest spot stays the same.
local lastSpot, lastDefID, lastFacing, lastKnownCells, ranked, cells, lastFrame
local lastX, lastZ, lastBest, lastIncome
local function SnapMexPosition(uDefID, x, z, facing)
	local spot = GetClosestMetalSpot(x, z)
	if not spot then return end
	local known = WG.knownMetalCells
	if spot ~= lastSpot or uDefID ~= lastDefID or facing ~= lastFacing or known ~= lastKnownCells then
		ranked = WG.GetMexPositions(spot, uDefID, facing, false)
		cells = #ranked > 0 and NearbyMetal(spot, known)
		lastKnownCells = known
		lastSpot, lastDefID, lastFacing, lastFrame = spot, uDefID, facing, nil
	end
	if not cells then return end
	local frame = Spring.GetGameFrame()
	if frame ~= lastFrame then
		UpdateYields(spot, ranked, cells, mexDepth[uDefID])
		lastFrame = frame
	elseif x == lastX and z == lastZ then
		-- Share the same result between the preview, tooltip and build order.
		return lastBest, lastIncome
	end
	lastX, lastZ, lastBest, lastIncome = x, z, nil, nil
	if not ranked[1].income or ranked[1].income == 0 then
		lastIncome = 0
		return nil, 0
	end

	local best, bestDist = nil, math.huge
	for i = 1, #ranked do
		local pos = ranked[i]
		if best and pos.income < best.income then break end
		local dx, dz = x - pos[1], z - pos[3]
		local dist = dx*dx + dz*dz
		if dist < bestDist and (not WG.Fog or WG.Fog.CanBuild(uDefID, pos[1], pos[3], facing))
			and spTestBuildOrder(uDefID, pos[1], pos[2], pos[3], facing) ~= 0 then
			best, bestDist = pos, dist
			if dist == 0 then break end
		end
	end
	if best then
		lastIncome = best.income
		if bestDist > 0 then lastBest = best end
	end
	return lastBest, lastIncome
end

local function DoLine(x1, y1, z1, x2, y2, z2)
    gl.Vertex(x1, y1, z1)
    gl.Vertex(x2, y2, z2)
end

------------------------------------------------------------
-- Callins
------------------------------------------------------------

function widget:Initialize()
	for _, name in ipairs(mapBlackList) do
		if Game.mapName == name then
			widgetHandler:RemoveWidget(self)
			return
		end
	end
	WG.SnapMexPosition = SnapMexPosition
	self:PlayerChanged()
end

function widget:Shutdown()
	WG.SnapMexPosition = nil
end

function widget:PlayerChanged()
	if Spring.GetGameFrame() > 0 and Spring.GetSpectatingState() then
		widgetHandler:RemoveWidget(self)
	end
end

function widget:DrawWorld()
	-- Initial Queue handles its own preview before the game starts.
	if Spring.GetGameFrame() == 0 then return end
	local _, cmdID = spGetActiveCommand()
	if not (cmdID and mexDepth[-cmdID]) then return end

	local mx, my = spGetMouseState()
	local _, pos = spTraceScreenRay(mx, my, true)
	if not pos then return end

	local bface = Spring.GetBuildFacing()
	local bx, by, bz = Spring.Pos2BuildPos(-cmdID, pos[1], pos[2], pos[3], bface)
	local bestPos = SnapMexPosition(-cmdID, bx, bz, bface)
	if not bestPos then return end

	-- Draw !
	gl.DepthTest(false)
	
	gl.LineWidth(1.49)
    gl.Color(1, 1, 0, 0.5)
    gl.BeginEnd(GL.LINE_STRIP, DoLine, bx, by, bz, bestPos[1], bestPos[2], bestPos[3])
	gl.LineWidth(1.0)
	
	gl.DepthTest(true)
	gl.DepthMask(true)
	
	gl.Color(1, 1, 1, 0.5)
	gl.PushMatrix()
		gl.Translate(bestPos[1], bestPos[2], bestPos[3])
		gl.Rotate(90 * bface, 0, 1, 0)
		gl.UnitShape(-cmdID, Spring.GetMyTeamID(), false, true , true)
	gl.PopMatrix()
	
	gl.DepthTest(false)
	gl.DepthMask(false)
end

local issuing = false
function widget:CommandNotify(cmdID, cmdParams, cmdOpts)
	if issuing or not mexDepth[-cmdID] or Spring.GetGameFrame() == 0 then return end
	local facing = cmdParams[4] or Spring.GetBuildFacing()
	local best = SnapMexPosition(-cmdID, cmdParams[1], cmdParams[3], facing)
	if not best then return end

	local params = {best[1], best[2], best[3], facing}
	issuing = true
	local handled = widgetHandler:CommandNotify(cmdID, params, cmdOpts)
	issuing = false
	if not handled then Spring.GiveOrder(cmdID, params, cmdOpts.coded) end
	return true
end
