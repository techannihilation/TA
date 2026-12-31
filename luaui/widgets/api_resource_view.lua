function widget:GetInfo()
	return {
		name = "Known Resources",
		desc = "Provide only discovered deposits to placement and income tools",
		layer = -29999, -- after Metalspot Finder
		enabled = true,
		required = true,
	}
end

local options = Spring.GetModOptions()
local dedicated = VFS.FileExists("mapconfig/ta_resources.lua", VFS.MAP)
local mapGenerator = VFS.FileExists("luarules/gadgets/map_setup.lua", VFS.MAP)
	and VFS.FileExists("luarules/gadgets/include/mex_utilities.lua", VFS.MAP)
if not (options.mo_fogofwar or dedicated or (options.mo_startspots and not mapGenerator)) then return false end

local size, width = Game.metalMapSquareSize, Spring.GetMetalMapSize()
local floor, min, max = math.floor, math.min, math.max
local resources, natural, groups, amounts, lastGrid
local requested = true

-- Build the same row extents that the regular metal scanner gives Mex Snap.
local function group(spot)
	local left, right = {}, {}
	local minX, minZ, maxX, maxZ, total = math.huge, math.huge, 0, 0, 0
	for index, value in pairs(spot.cells) do
		local x = (index % width + 0.5) * size
		local z = (floor(index / width) + 0.5) * size
		left[z], right[z] = min(left[z] or x, x), max(right[z] or x, x)
		minX, maxX = min(minX, x), max(maxX, x)
		minZ, maxZ = min(minZ, z), max(maxZ, z)
		amounts[index], total = value, total + value
	end
	if total > 0 then
		groups[#groups + 1] = {
			key = spot.key, x = spot.x, z = spot.z, y = Spring.GetGroundHeight(spot.x, spot.z),
			minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ,
			left = left, right = right, worth = total,
		}
	end
end

local function cell(_, index)
	if amounts[index] then return amounts[index] end
	if resources.dedicated or resources.blocked[index] then return end
	local col, row = index % width, floor(index / width)
	if not WG.Fog or WG.Fog.IsScouted((col + 0.5) * size, (row + 0.5) * size) then
		return Spring.GetMetalAmount(col, row)
	end
end

local function visible(managed, native)
	local result = {}
	for i = 1, #managed do result[i] = managed[i] end
	for _, spot in ipairs(native) do
		-- A continuous metal field is not a single deposit. Its individual
		-- cells remain available to F4, the prospector and ordinary builds.
		if not WG.Fog or (WG.Fog.IsScouted(spot.x, spot.z) and
			(not spot.left or (spot.maxX - spot.minX < 2 * Game.extractorRadius
				and spot.maxZ - spot.minZ < 2 * Game.extractorRadius))) then
			result[#result + 1] = spot
		end
	end
	return result
end

local function refresh()
	local grid = WG.Fog and WG.Fog.Revision()
	if not resources or lastGrid == grid then return end
	lastGrid = grid
	WG.metalSpots = visible(groups, natural)
	WG.knownGeoSpots = resources.geo
	-- New identity invalidates the yield cache. Read continuous metal maps
	-- lazily instead of rebuilding millions of cells on every LOS change.
	WG.knownMetalCells = setmetatable({}, {__index = cell})
end

local function receive(layout)
	if requested then
		widgetHandler:DeregisterGlobal("TAResourceRequest")
		requested = false
	end
	local first = not resources
	resources, WG.startResources = layout, layout
	groups, amounts, lastGrid = {}, {}, false
	for _, spot in ipairs(layout.metal) do group(spot) end
	if layout.dedicated then
		natural = {}
	elseif first then
		-- On LuaUI reload the scanner also sees committed generated cells.
		if layout.ready and (next(amounts) or next(layout.blocked)) and WG.FindNaturalSpots then
			natural = WG.FindNaturalSpots(setmetatable({}, {__index = function(_, i)
				return amounts[i] or layout.blocked[i]
			end}))
		end
	end
	refresh()
end

function widget:Initialize()
	natural = WG.metalSpots or {}
	WG.startResources = {metal = {}, geo = {}, blocked = {}, ready = false}
	WG.metalSpots, WG.knownGeoSpots, WG.knownMetalCells = {}, {}, {}
	widgetHandler:RegisterGlobal("TAResourceView", receive)
	widgetHandler:RegisterGlobal("TAResourceRequest", function() end)
end

function widget:Update()
	refresh()
end

function widget:WorldTooltip(kind, x, y, z)
	if kind == "feature" and WG.Fog then
		local fx, _, fz = Spring.GetFeaturePosition(x)
		if fx and not WG.Fog.IsScouted(fx, fz) then return "Unexplored" end
	elseif kind == "ground" and z then
		if WG.Fog and not WG.Fog.IsExplored(x, z) then return "Unexplored" end
		if WG.Fog and not WG.Fog.IsScouted(x, z) then
			return ("Position %d, %d   Elevation %d"):format(x, z, y)
		end
		-- Use one format everywhere. Switching only over a hidden cell would
		-- itself reveal a deposit when playing without the terrain mask.
		local _, terrain, _, hardness, tank, bot, hover, ship = Spring.GetGroundInfo(x, z)
		local metal = WG.knownMetalCells[floor(z / size) * width + floor(x / size)] or 0
		return ("Pos %.0f %.0f Elevation %.0f\nTerrain type %s\nSpeeds T/K/H/S %.2f %.2f %.2f %.2f\nHardness %.0f Metal %.1f")
			:format(x, z, y, terrain, tank, bot, hover, ship, hardness * Game.mapHardness, metal)
	end
end

local function points(spots)
	for _, spot in ipairs(spots) do gl.Vertex(spot.x, spot.z) end
end

function widget:DrawInMiniMap()
	if Spring.GetMapDrawMode() ~= "metal" then return end
	gl.PushMatrix()
	gl.LoadIdentity()
	gl.Translate(0.5, 0.5, 0)
	gl.Rotate(math.deg(Spring.GetMiniMapRotation()), 0, 0, 1)
	gl.Translate(-0.5, 0.5, 0)
	gl.Scale(1 / Game.mapSizeX, -1 / Game.mapSizeZ, 1)
	gl.PointSize(3)
	gl.Color(0.45, 1, 0.65, 1)
	gl.BeginEnd(GL.POINTS, points, WG.metalSpots)
	gl.Color(1, 0.85, 0.15, 1)
	gl.BeginEnd(GL.POINTS, points, WG.knownGeoSpots)
	gl.Color(1, 1, 1, 1)
	gl.PointSize(1)
	gl.PopMatrix()
end

function widget:Shutdown()
	widgetHandler:DeregisterGlobal("TAResourceView")
	if requested then widgetHandler:DeregisterGlobal("TAResourceRequest") end
	WG.startResources, WG.knownGeoSpots, WG.knownMetalCells = nil, nil, nil
	WG.metalSpots = natural
end
