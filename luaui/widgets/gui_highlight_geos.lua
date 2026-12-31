
function widget:GetInfo()
	return {
		name      = 'Highlight Geos',
		desc      = 'Highlights geothermal spots when in metal map view',
		author    = 'Niobium',
		version   = '1.0',
		date      = 'Mar, 2011',
		license   = 'GNU GPL, v2 or later',
		layer     = 0,
		enabled   = true,  --  loaded by default?
	}
end

----------------------------------------------------------------
-- Globals
----------------------------------------------------------------
local geoDisplayList, knownVents, lastView
local dirty = false

----------------------------------------------------------------
-- Speedups
----------------------------------------------------------------
local glLineWidth = gl.LineWidth
local glDepthTest = gl.DepthTest
local glCallList = gl.CallList
local glColor = gl.Color
local glVertex = gl.Vertex
local glBeginEnd = gl.BeginEnd
local spGetMapDrawMode = Spring.GetMapDrawMode

local isGeo = {}

for uDefID, uDef in pairs(UnitDefs) do
  if uDef.needGeo then --Should only seletect real radar units
    isGeo[uDefID] = true
  end
end

----------------------------------------------------------------
-- Functions
----------------------------------------------------------------
local function PillarVerts(x, y, z)
	glColor(1, 1, 0, 1)
	glVertex(x, y +500, z)
	glColor(1, 1, 0, 0)
	glVertex(x, y +1000, z)
	glColor(1, 1, 0, 1)
	glVertex(x, y +500 , z)
	glColor(1, 1, 0, 0)
	glVertex(x, y, z)
end

local function HighlightGeos()
	if WG.startResources then
		for _, spot in ipairs(WG.knownGeoSpots or {}) do
			glBeginEnd(GL.LINE_STRIP, PillarVerts, spot.x, Spring.GetGroundHeight(spot.x, spot.z), spot.z)
		end
		return
	end
	if knownVents then
		for i = 1, #knownVents do
			local spot = knownVents[i]
			glBeginEnd(GL.LINE_STRIP, PillarVerts, spot.x, Spring.GetGroundHeight(spot.x, spot.z), spot.z)
		end
		return
	end
	local features = Spring.GetAllFeatures()
	for i = 1, #features do
		local fID = features[i]
		local def = FeatureDefs[Spring.GetFeatureDefID(fID)]
		if def and def.geoThermal then
			local fx, fy, fz = Spring.GetFeaturePosition(fID)
			-- Removed pre-game vents can remain parked at the origin until frame 1.
			if fx and (fx ~= 0 or fz ~= 0) then
				glBeginEnd(GL.LINE_STRIP, PillarVerts, fx, fy, fz)
			end
		end
	end
end

----------------------------------------------------------------
-- Callins
----------------------------------------------------------------

local function ClearDisplayList()
	if geoDisplayList then
		gl.DeleteList(geoDisplayList)
		geoDisplayList = nil
	end
end

function widget:Initialize()
	widgetHandler:RegisterGlobal("GeoSpotsChanged", function(spots)
		-- A list supplies the full local view, including remembered vents.
		-- An ordinary layout refresh has no payload.
		if type(spots) == "table" then knownVents = spots end
		dirty = true
	end)
end

function widget:DrawWorld()
	local _, cmdID = Spring.GetActiveCommand()
	if spGetMapDrawMode() ~= 'metal' and not (cmdID and isGeo[-cmdID]) then
		ClearDisplayList()
		return
	end

	if lastView ~= WG.knownGeoSpots then
		lastView, dirty = WG.knownGeoSpots, true
	end
	if dirty then
		ClearDisplayList()
		dirty = false
	end
	if not geoDisplayList then
		geoDisplayList = gl.CreateList(HighlightGeos)
	end
	glLineWidth(20)
	glDepthTest(true)
	glCallList(geoDisplayList)
	glColor(1, 1, 1, 1)
	glLineWidth(1)
end

function widget:Shutdown()
	widgetHandler:DeregisterGlobal("GeoSpotsChanged")
	ClearDisplayList()
end
