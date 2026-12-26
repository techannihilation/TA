function widget:GetInfo()
	return {
		name = "Unit Group Number",
		desc = "Display which group all units belongs to",
		author = "Floris",
		date = "May 2022",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = true
	}
end

local cutoffDistance = 3500
local falloffDistance = 2500
local cutoffSq = cutoffDistance * cutoffDistance
local falloffSq = falloffDistance * falloffDistance
local hideBelowGameframe = 100
local fontSize = 13

local GetGroupList = Spring.GetGroupList
local GetGroupUnits = Spring.GetGroupUnits
local GetUnitGroup = Spring.GetUnitGroup
local GetGameFrame = Spring.GetGameFrame
local IsGuiHidden = Spring.IsGUIHidden
local spIsUnitInView = Spring.IsUnitInView
local spGetUnitViewPosition = Spring.GetUnitViewPosition
local spGetCameraPosition = Spring.GetCameraPosition
local sqrt = math.sqrt

local members, memberFrame = {}
local heightPlane = {{0, -1, 0, 0}}
local highUnits, heightFrame, heightLimit
local gameStarted = (Spring.GetGameFrame() > 0)
local dlists

local fontSizeHeadline = 64
local fontPath = "LuaRules/Fonts/LCD2U___.TTF"
local font = gl.LoadFont( fontPath, fontSizeHeadline )

local crashing = {}

local spGetUnitMoveTypeData = Spring.GetUnitMoveTypeData
local unitCanFly = {}
for unitDefID, unitDef in pairs(UnitDefs) do
	if unitDef.canFly then
		unitCanFly[unitDefID] = true
	end
end

function widget:GameStart()
	gameStarted = true
	widget:PlayerChanged()
end

function widget:PlayerChanged(playerID)
	members = {}
	heightFrame = nil
	if Spring.GetSpectatingState() and (Spring.GetGameFrame() > 0 or gameStarted) then
		widgetHandler:RemoveWidget()
		return
	end
end

function widget:GroupChanged(groupID)
	members[groupID] = nil
end

function widget:ViewResize()
	if dlists then
		for i, _ in ipairs(dlists) do
			gl.DeleteList(dlists[i])
		end
	end
	dlists = {}
	for i = 0, 9 do
		dlists[i] = gl.CreateList(function()
			font:Begin()
			font:Print("\255\200\255\200" .. i, 20.0, -10.0, fontSize, "cno")
			font:End()
		end)
	end
end

function widget:Initialize()
	widget:ViewResize()
end

function widget:Shutdown()
	if dlists then
		for i, _ in ipairs(dlists) do
			gl.DeleteList(dlists[i])
		end
		dlists = {}
	end
end

function widget:UnitDestroyed(unitID, unitDefID, unitTeam, attackerID, attackerDefID, attackerTeam)
	crashing[unitID] = nil
end

function widget:UnitDamaged(unitID, unitDefID, unitTeam, damage, paralyzer)
	if unitCanFly[unitDefID] and spGetUnitMoveTypeData(unitID).aircraftState == "crashing" then
		crashing[unitID] = true
	end
end

local function drawNumber(unitID, list, camX, camY, camZ)
	if crashing[unitID] or not spIsUnitInView(unitID) then return end
	local x, y, z = spGetUnitViewPosition(unitID)
	local dx, dy, dz = camX - x, camY - y, camZ - z
	local distanceSq = dx * dx + dy * dy + dz * dz
	if distanceSq >= cutoffSq then return end
	gl.PushMatrix()
	gl.Translate(x, y, z)
	if distanceSq > falloffSq then
		local scale = 1 - (sqrt(distanceSq) - falloffDistance) / cutoffDistance
		gl.Scale(scale, scale, scale)
	end
	gl.Billboard()
	gl.CallList(list)
	gl.PopMatrix()
end

function widget:DrawWorld()
	local frame = GetGameFrame()
	if IsGuiHidden() or frame < hideBelowGameframe then
		return
	end
	local groups = GetGroupList()
	if not next(groups) then return end
	local camX, camY, camZ = spGetCameraPosition()
	local count = 0
	for _, size in pairs(groups) do count = count + size end
	-- At strategic zoom, ask the engine for high flyers instead of walking
	-- entire groups. Keep room for interpolation and a descending camera.
	local minY = camY - cutoffDistance
	if count >= 256 and minY > select(4, Spring.GetGroundExtremes()) + 1024 then
		if heightFrame ~= frame or minY < heightLimit then
			heightFrame, heightLimit = frame, minY - 128
			heightPlane[1][4] = heightLimit - 512
			highUnits = Spring.GetUnitsInPlanes(heightPlane)
		end
		for i = 1, #highUnits do
			local id = highUnits[i]
			local list = dlists[GetUnitGroup(id)]
			if list then drawNumber(id, list, camX, camY, camZ) end
		end
		return
	end
	-- A LuaUI edit can swap equal-sized groups before GroupChanged arrives.
	-- Only reuse members across draws of the same tick, never during pause.
	local _, _, paused = Spring.GetGameSpeed()
	local refresh = paused or memberFrame ~= frame
	memberFrame = frame
	for groupID, size in pairs(groups) do
		local list = dlists[groupID]
		if list then
			local units = members[groupID]
			if refresh or not units or #units ~= size then
				units = GetGroupUnits(groupID)
				members[groupID] = units
			end
			for i = 1, #units do
				drawNumber(units[i], list, camX, camY, camZ)
			end
		end
	end
end
