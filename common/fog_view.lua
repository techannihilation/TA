-- Shared by the simulation, unsynced LuaRules and the local LuaUI mirror.
-- Match sensors.los.losMipLevel in gamedata/modrules.lua. Recoil indexes
-- ground LOS by truncating the world coordinates divided by this size.
local cellSize = Game.squareSize * 2 ^ 3
local width = math.max(1, math.floor(Game.mapSizeX / cellSize))
local height = math.max(1, math.floor(Game.mapSizeZ / cellSize))
local metalSize = Game.metalMapSquareSize
local metalWidth = Game.mapSizeX / metalSize
local floor, min, max, abs = math.floor, math.min, math.max, math.abs

local function inMap(x, z)
	return x and z and x >= 0 and z >= 0 and x < Game.mapSizeX and z < Game.mapSizeZ
end

local function addStartBox(boxes, ally)
	if not ally or ally < 0 then return end
	local x1, z1, x2, z2 = Spring.GetAllyTeamStartBox(ally)
	if not x1 or x2 <= x1 or z2 <= z1 then return end
	if x1 <= 0 and z1 <= 0 and x2 >= Game.mapSizeX and z2 >= Game.mapSizeZ then return end
	boxes[#boxes + 1] = {x1, z1, x2, z2}
end

local function newView(getResources)
	local view = {}
	local ally, team, full
	local boxes
	local seen, cells = {}, {}
	local firstUnknown = 0
	local revision = 0
	local layout, layoutRevision, managed

	function view.Reset(allyID, teamID, fullView, history)
		ally, team, full = allyID, teamID, fullView
		-- Each source has its own discovery count, even when two alliances
		-- have explored the same cells. Gaia has no exploration history.
		local sources = {}
		if full then
			local gaia = Spring.GetGaiaTeamID()
			for _, id in ipairs(Spring.GetTeamList()) do
				if id ~= gaia then sources[Spring.GetTeamAllyTeamID(id)] = 0 end
			end
		else
			sources[ally] = 0
		end
		boxes = {}
		for source in pairs(sources) do addStartBox(boxes, source) end
		seen, cells = {}, {}
		firstUnknown = 0
		revision = revision + 1
		if history then view.Append(history) end
		return sources
	end

	function view.Append(delta)
		local before = #cells
		for i = 1, #delta do
			local index = delta[i]
			if not full or not seen[index] then
				cells[#cells + 1] = index
				seen[index] = true
			end
		end
		if #cells > before then revision = revision + 1 end
	end

	function view.Revision()
		return revision
	end

	function view.LayoutChanged()
		revision = revision + 1
	end

	function view.GetGrid()
		return cells, boxes
	end

	local function inBox(x1, z1, x2, z2)
		for i = 1, #boxes do
			local box = boxes[i]
			if x1 >= box[1] and z1 >= box[2] and x2 <= box[3] and z2 <= box[4] then return true end
		end
		return false
	end

	-- Exploration only grows between resets. Resume at the first gap and
	-- count a start-box cell only when the entire cell is inside the box.
	function view.IsMapExplored()
		if #cells == width * height then return true end
		if #boxes == 0 then return false end
		while firstUnknown < width * height do
			if not seen[firstUnknown] then
				local x = (firstUnknown % width) * cellSize
				local z = floor(firstUnknown / width) * cellSize
				if not inBox(x, z, x + cellSize, z + cellSize) then return false end
			end
			firstUnknown = firstUnknown + 1
		end
		return true
	end

	function view.IsScouted(x, z)
		if not inMap(x, z) then return false end
		return seen[floor(z / cellSize) * width + floor(x / cellSize)] == true
	end

	-- Inclusive grid bounds for the renderer. The start box has its own fade.
	function view.AreCellsScouted(x1, z1, x2, z2)
		if x1 < 0 or z1 < 0 or x2 >= width or z2 >= height then return false end
		if (x2 - x1 + 1) * (z2 - z1 + 1) > #cells then return false end
		for row = z1, z2 do
			local base = row * width
			for index = base + x1, base + x2 do
				if not seen[index] then return false end
			end
		end
		return true
	end

	function view.IsExplored(x, z)
		return view.IsScouted(x, z) or (inMap(x, z) and inBox(x, z, x, z)) or false
	end

	-- Start rectangles reveal fixed metal. An enemy starting deposit still
	-- requires real ground LOS even when start rectangles overlap.
	function view.IsMetalKnown(x, z, owner)
		if owner then return view.IsScouted(x, z) end
		return view.IsExplored(x, z)
	end

	-- Every portion of the snapped building must be either remembered LOS or
	-- inside the actual start rectangle, which need not be LOS-grid aligned.
	local function exploredFootprint(x1, z1, x2, z2)
		if inBox(x1, z1, x2, z2) then return true end
		for row = floor(z1 / cellSize), floor((z2 - 1) / cellSize) do
			for col = floor(x1 / cellSize), floor((x2 - 1) / cellSize) do
				if not seen[row * width + col] and not inBox(
					max(x1, col * cellSize), max(z1, row * cellSize),
					min(x2, (col + 1) * cellSize), min(z2, (row + 1) * cellSize)
				) then return false end
			end
		end
		return true
	end

	-- Start resources are a separate grant. Knowing one never reveals the
	-- terrain around it. During placement only the team's own preview counts.
	local function assigned(resources, spot, builderTeam)
		local owner = spot.teamID
		return owner and (owner == builderTeam or
			(resources.ready and Spring.GetTeamAllyTeamID(owner) == ally))
	end

	local function hasMetal(x, z, dx, dz, radius, explored, builderTeam)
		local radiusSq = radius * radius
		local resources = getResources()
		if resources ~= layout or (resources and resources.revision ~= layoutRevision) then
			layout, layoutRevision = resources, resources and resources.revision
			managed = {}
			if resources then
				for _, spot in ipairs(resources.metal) do
					for index in pairs(spot.cells) do managed[index] = true end
				end
			end
		end
		if resources then
			for _, spot in ipairs(resources.metal) do
				local granted = assigned(resources, spot, builderTeam)
				if (explored and (granted or view.IsMetalKnown(spot.x, spot.z, spot.teamID)))
					or (granted and abs(spot.x - x) <= dx and abs(spot.z - z) <= dz) then
					for index, amount in pairs(spot.cells) do
						local mx = (index % metalWidth + 0.5) * metalSize
						local mz = (floor(index / metalWidth) + 0.5) * metalSize
						if amount > 0 and (mx - x)^2 + (mz - z)^2 < radiusSq then return true end
					end
				end
			end
		end
		if not explored then return false end
		-- Match ExtractorBuilding::SetExtractionRangeAndDepth. Test knowledge
		-- before reading the raw metal map, including on metal-everywhere maps.
		local first = max(0, floor((x - radius) / metalSize))
		local last = min(metalWidth - 1, floor((x + radius) / metalSize))
		local bottomRow = min(Game.mapSizeZ / metalSize - 1, floor((z + radius) / metalSize))
		for row = max(0, floor((z - radius) / metalSize)), bottomRow do
			local mz = (row + 0.5) * metalSize
			for col = first, last do
				local mx = (col + 0.5) * metalSize
				local index = row * metalWidth + col
				if (mx - x)^2 + (mz - z)^2 < radiusSq and view.IsExplored(mx, mz)
					and not (managed and managed[index])
					and not (resources and resources.blocked and resources.blocked[index])
					and Spring.GetMetalAmount(col, row) > 0 then return true end
			end
		end
		return false
	end

	local function hasVent(x, z, dx, dz, explored, builderTeam)
		-- Same strict inner rectangle as CGameHelper::TestUnitBuildSquare.
		dx, dz = dx - Game.squareSize / 2, dz - Game.squareSize / 2
		local resources = getResources()
		if resources then
			for _, spot in ipairs(resources.geo) do
				if abs(spot.x - x) < dx and abs(spot.z - z) < dz and
					(assigned(resources, spot, builderTeam) or
						(explored and view.IsScouted(spot.x, spot.z))) then return true end
			end
		end
		if not explored then return false end
		for _, id in ipairs(Spring.GetFeaturesInRectangle(x - dx, z - dz, x + dx, z + dz)) do
			local def = FeatureDefs[Spring.GetFeatureDefID(id)]
			if def and def.geoThermal then
				local fx, _, fz = Spring.GetFeaturePosition(id)
				if fx and abs(fx - x) < dx and abs(fz - z) < dz and view.IsScouted(fx, fz) then return true end
			end
		end
		return false
	end

	-- Only answers the fog rule. The normal build checks still apply.
	function view.CanBuild(defID, x, z, facing, builderTeam)
		local def = UnitDefs[defID]
		if not def or not inMap(x, z) then return false end
		facing = floor(abs(facing or 0)) % 4
		local bx, _, bz = Spring.Pos2BuildPos(defID, x, 0, z, facing)
		if not bx then return false end
		local dx, dz = def.xsize * Game.squareSize / 2, def.zsize * Game.squareSize / 2
		if facing % 2 == 1 then dx, dz = dz, dx end
		if bx - dx < 0 or bz - dz < 0 or bx + dx > Game.mapSizeX or bz + dz > Game.mapSizeZ then return false end
		local explored = exploredFootprint(bx - dx, bz - dz, bx + dx, bz + dz)
		if def.needGeo then return hasVent(bx, bz, dx, dz, explored, builderTeam or team) end
		if def.extractsMetal > 0 then
			return hasMetal(bx, bz, dx, dz, def.extractRange, explored, builderTeam or team)
		end
		return explored
	end

	return view
end

return {New = newView, size = cellSize, width = width, height = height}
