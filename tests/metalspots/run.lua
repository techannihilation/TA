-- Run from the repository root with lua5.1 tests/metalspots/run.lua.
-- A rectangular map with six interior deposits, a strip ending on the last
-- scanned column and a deposit in the unscanned outer ring.
local width, height = 24, 14
local cells = {}
for _, z in ipairs({1, 12}) do
	for _, x in ipairs({1, 10, 22}) do
		cells[z * width + x] = 500
	end
end
cells[12 * width + 21] = 250
cells[7 * width] = 450

local reads = 0
local interior = (width - 2) * (height - 2)
local function getMetalAmount(x, z)
	if reads < interior then
		assert(x == 1 + reads % (width - 2) and z == 1 + math.floor(reads / (width - 2)), "scan order")
	end
	reads = reads + 1
	assert(x >= 0 and x < width and z >= 0 and z < height, "map bounds")
	return cells[z * width + x] or 0
end

local function loadFinder(path)
	reads = 0
	local env = {
		Game = {mapSizeX = width * 16, mapSizeZ = height * 16, metalMapSquareSize = 16, extractorRadius = 23},
		UnitDefNames = {cormex = {xsize = 6, zsize = 6}},
		Spring = {GetMetalAmount = getMetalAmount, GetGroundHeight = function(x, z) return x + z end, Log = function() end},
		VFS = {FileExists = function() return false end},
		gadgetHandler = {IsSyncedCode = function() return true end},
		widgetHandler = {RemoveWidget = function() end},
		gadget = {}, widget = {}, GG = {}, WG = {}, LOG = {}, _G = {},
	}
	setfenv(assert(loadfile(path)), setmetatable(env, {__index = _G}))()
	return env
end

local rules = loadFinder("luarules/gadgets/mex_spot_finder.lua")
rules.gadget:Initialize()
local gg = rules.GG
assert(#gg.metalSpots == 6 and gg.metalSpots == rules._G.metalSpots)
for _, z in ipairs({24, 200}) do
	for _, x in ipairs({24, 168, 360}) do
		local spot = gg.metalSpots[gg.metalSpotsByPos[x][z]]
		assert(spot.x == x and spot.z == z and spot.y == x + z)
		assert(spot.metal == (x == 360 and z == 200 and 0.75 or 0.5), "extractor income")
	end
end
assert(gg.IntegrateMetal(360, 200, 16) == 0.5, "strict extraction radius")
assert(gg.IntegrateMetal(0, 112) == 0.45, "border income")

local ui = loadFinder("luaui/widgets/api_metalspot_finder.lua")
ui.widget:Initialize()
assert(reads == interior and #ui.WG.metalSpots == 6)
local foundStrip = false
for _, spot in ipairs(ui.WG.metalSpots) do
	if spot.worth == 750 then
		assert(spot.x == 352 and spot.z == 200, "strip center")
		assert(spot.left[200] == 344 and spot.right[200] == 360, "strip bounds")
		foundStrip = true
	end
end
assert(foundStrip, "missing rightmost strip")
print("Metal spot regression checks passed")
