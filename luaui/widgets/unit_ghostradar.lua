function widget:GetInfo()
	return {
		name = "Ghost Radar",
		desc = "Shows previously identified mobile units on radar",
		author = "very_bad_soldier",
		license = "GNU GPL v2",
		layer = 0,
		enabled = true,
	}
end

local spGetUnitPosition = Spring.GetUnitPosition
local spIsUnitInView = Spring.IsUnitInView
local spGetGameFrame = Spring.GetGameFrame
local spGetCameraPosition = Spring.GetCameraPosition
local spGetCameraRotation = Spring.GetCameraRotation
local spGetCameraFOV = Spring.GetCameraFOV
local spIsUnitIcon = Spring.IsUnitIcon
local spUnitIconGetDraw = Spring.UnitIconGetDraw

local known, active = {}, {}
local byDef, byTexture, visible = {}, {}, {}
local shader, drawParams, vertices, indices
local allyTeam, lastFrame
local tooHigh, behind = false, false

-- Keep identification across radar gaps, but only iterate radar-only contacts.
local function deactivate(contact)
	local slot = contact.slot
	if not slot then return end
	local last = active[#active]
	active[slot] = last
	last.slot = slot
	active[#active] = nil
	contact.slot = nil
	lastFrame = nil
end

local function activate(contact)
	if contact.slot or contact.los then return end
	contact.slot = #active + 1
	contact.frame = nil
	-- A reacquired contact can have a generic dot instead of its original icon.
	contact.iconLimits = nil
	contact.coveragePass = nil
	active[contact.slot] = contact
	lastFrame = nil
end

local function forget(unitID)
	local contact = known[unitID]
	if not contact then return end
	deactivate(contact)
	known[unitID] = nil
end

-- Models sharing both textures can use one multi-draw, even across teams.
local function batchFor(defID)
	local batch = byDef[defID]
	if batch ~= nil then return batch end
	local def = UnitDefs[defID]
	-- Recoil draws its own ghosts for e.g. nano turrets without a yardMap.
	if not def or def.leavesGhost or def.isBuilding or def.isFactory or tonumber(def.customParams.los_only) == 1 then
		byDef[defID] = false
		return false
	end
	local model = def.model
	local textures = model and model.textures
	if not textures or not textures.tex1 or not textures.tex2 then
		byDef[defID] = false
		return false
	end
	local key = textures.tex1:lower() .. "|" .. textures.tex2:lower()
	batch = byTexture[key]
	if not batch then
		batch = {
			diffuse = "%" .. defID .. ":0", material = "%" .. defID .. ":1",
			defs = {}, data = {}, count = 0, capacity = 0,
		}
		byTexture[key] = batch
	end
	byDef[defID] = batch
	return batch
end

local function identify(unitID, teamID, inLos)
	local defID = Spring.GetUnitDefID(unitID)
	local batch = defID and batchFor(defID)
	if not batch or not teamID then
		forget(unitID)
		return
	end
	local contact = known[unitID] or {id = unitID}
	deactivate(contact)
	contact.batch, contact.defID, contact.team, contact.los = batch, defID, teamID, inLos
	known[unitID] = contact
	if not inLos then activate(contact) end
end

function widget:UnitEnteredLos(unitID, teamID)
	identify(unitID, teamID, true)
end

function widget:UnitLeftLos(unitID)
	local contact = known[unitID]
	if not contact then return end
	contact.los = false
	-- The two low bits are LOS and radar. Avoid allocating a table per transition.
	local state = Spring.GetUnitLosState(unitID, allyTeam, true)
	if state and state % 4 == 2 then activate(contact) end
end

function widget:UnitEnteredRadar(unitID)
	local contact = known[unitID]
	if contact then activate(contact) end
end

function widget:UnitLeftRadar(unitID)
	local contact = known[unitID]
	if contact then deactivate(contact) end
end

function widget:UnitCreated(unitID)
	forget(unitID)
end

function widget:UnitDestroyed(unitID)
	forget(unitID)
end

function widget:UnitGiven(unitID, _, teamID)
	local contact = known[unitID]
	if not contact then return end
	if Spring.IsUnitAllied(unitID) then
		forget(unitID)
	else
		contact.team = teamID
		lastFrame = nil
	end
end

function widget:PlayerChanged()
	if Spring.GetSpectatingState() then
		widgetHandler:RemoveWidget(self)
		return
	end
	local current = Spring.GetLocalAllyTeamID()
	if current == allyTeam then return end
	allyTeam, lastFrame = current, nil
	known, active = {}, {}
	-- A reload must not identify unknown radar blips.
	for _, id in ipairs(Spring.GetAllUnits()) do
		if not Spring.IsUnitAllied(id) then
			local state = Spring.GetUnitLosState(id)
			if state and state.typed and (state.los or state.radar) then
				identify(id, Spring.GetUnitTeam(id), state.los)
			end
		end
	end
end

local function releaseBatch(batch)
	if batch.vao then batch.vao:Delete() end
	if batch.buffer then batch.buffer:Delete() end
end

local function upload(batch)
	local count = batch.count
	if count > batch.capacity then
		releaseBatch(batch)
		local capacity = 8
		while capacity < count do capacity = capacity * 2 end
		batch.capacity = capacity
		local buffer = assert(gl.GetVBO(GL.ARRAY_BUFFER, true))
		buffer:Define(capacity, {
			{id = 6, name = "definition", type = GL.UNSIGNED_INT, size = 4},
			{id = 7, name = "radar", size = 4},
		})
		local vao = assert(gl.GetVAO())
		vao:AttachVertexBuffer(vertices)
		vao:AttachIndexBuffer(indices)
		vao:AttachInstanceBuffer(buffer)
		batch.buffer, batch.vao = buffer, vao
		batch.rebuild = true
	end

	-- Only rebuild the draw commands if the visible model sequence changed.
	local defs = batch.defs
	if batch.rebuild or #defs ~= count then
		for i = #defs, count + 1, -1 do defs[i] = nil end
		batch.vao:ClearSubmission()
		batch.buffer:InstanceDataFromUnitDefIDs(defs, 6)
		batch.vao:AddUnitDefsToSubmission(defs)
		batch.rebuild = false
		batch.moved = true
	end
	if batch.moved then
		batch.buffer:Upload(batch.data, 7, 0, 1, count * 4)
		batch.moved = false
	end
end

local camX, camY, camZ, rotX, rotY, rotZ, fov, aspectFov
local dirX, dirY, dirZ, screenScale
local coverageX, coverageZ, coveragePass = 0, 0, 0
local PAN_STEP_SQ = 8 * 8

-- Approximate opaque inner radii of TA's common icons. Keep models under
-- unfamiliar or open silhouettes, even if the whole icon quad is large.
local coverage = {
	["bitmaps/defaultradardot.png"] = 0.96,
	["icons/sphere.png"] = 0.90,
	["icons/cross.png"] = 0.54,
	["icons/diamond.png"] = 0.70,
	["icons/tri-up.png"] = 0.49,
}

local limitsByDef = {}
local function iconLimits(contact)
	local icon = Spring.GetUnitIconData(contact.id, true)
	if not icon then return end
	local fill = coverage[icon.fileName]
	if not fill or icon.size <= 0 then return false end

	local defID = contact.defID
	local limits = limitsByDef[defID]
	if not limits then
		local d = Spring.GetUnitDefDimensions(defID)
		if not d or d.radius <= 0 then return false end
		-- The ghost uses the static pose. From above, tall units occupy
		-- only their XZ footprint, not the entire bounding sphere.
		local x = math.max(-d.minx, d.maxx)
		local z = math.max(-d.minz, d.maxz)
		limits = {radius = d.radius, footprintSq = math.min(d.radius ^ 2, x * x + z * z)}
		limitsByDef[defID] = limits
	end
	if not limits[icon.name] then
		-- Recoil draws radar contacts as icons regardless of UnitIconDist.
		-- World icon half-width = 0.4 * size * sqrt(min(distance, 8000)).
		local size = icon.size
		if icon.radiusAdjust and icon.name ~= "default" then size = size * limits.radius / 30 end
		local factor = (0.4 * size * fill) ^ 2
		limits[icon.name] = {
			top = limits.footprintSq / factor,
			tilt = (limits.radius ^ 2 - limits.footprintSq) / factor,
			screen = limits.radius / ((0.75 * size + 0.25) * fill),
		}
	end
	return limits[icon.name]
end

local function coveredByIcon(contact)
	if contact.iconLimits == nil then contact.iconLimits = iconLimits(contact) end
	local limits = contact.iconLimits
	if not limits then return false end
	local dx, dy, dz = contact.x - camX, contact.y - camY, contact.z - camZ
	if screenScale then
		local depth = dx * dirX + dy * dirY + dz * dirZ
		if depth * screenScale < limits.screen then return false end
	else
		-- Raised world icons can expose the model at shallow angles.
		local horizontalSq = dx * dx + dz * dz
		local verticalSq = dy * dy
		if horizontalSq >= verticalSq then return false end
		local distSq = horizontalSq + verticalSq
		local limit = limits.top + limits.tilt * (horizontalSq / distSq)
		if limit > 8000 or distSq < limit * limit then return false end
	end
	return spIsUnitIcon(contact.id) and spUnitIconGetDraw(contact.id)
end

local function refresh(frame)
	-- Reuse coverage during small pans within a tick. Always refresh the
	-- frustum for exposed ghosts and check newly visible contacts.
	local dx, dz = camX - coverageX, camZ - coverageZ
	if frame ~= lastFrame or dx * dx + dz * dz >= PAN_STEP_SQ then
		coverageX, coverageZ = camX, camZ
		coveragePass = coveragePass + 1
	end
	for i = #visible, 1, -1 do
		visible[i].count = 0
		visible[i] = nil
	end
	for i = 1, #active do
		local contact = active[i]
		local id = contact.id
		local checkCoverage = contact.coveragePass ~= coveragePass
		if (checkCoverage or not contact.covered) and spIsUnitInView(id) then
			if contact.frame ~= frame then
				-- GetUnitPosition includes the radar error for enemy contacts.
				contact.x, contact.y, contact.z = spGetUnitPosition(id)
				contact.frame = frame
			end
			if checkCoverage then
				contact.covered = contact.x and coveredByIcon(contact)
				contact.coveragePass = coveragePass
			end
			if contact.x and not contact.covered then
				local batch = contact.batch
				local n = batch.count + 1
				if n == 1 then visible[#visible + 1] = batch end
				batch.count = n
				if batch.defs[n] ~= contact.defID then
					batch.defs[n] = contact.defID
					batch.rebuild = true
				end
				local data, j = batch.data, 4 * n
				local x, y, z = contact.x, contact.y + 5, contact.z
				if data[j-3] ~= x or data[j-2] ~= y or data[j-1] ~= z or data[j] ~= contact.team then
					data[j-3], data[j-2], data[j-1], data[j] = x, y, z, contact.team
					batch.moved = true
				end
			end
		end
	end
	for i = 1, #visible do upload(visible[i]) end
end

local function viewChanged()
	local x, y, z = spGetCameraPosition()
	local rx, ry, rz = spGetCameraRotation()
	local v, h = spGetCameraFOV()
	local scale
	if Spring.GetConfigInt("UnitIconsAsUI", 0) == 1 then
		local w, height = Spring.GetViewGeometry()
		local pixels = math.max(1, math.max(w, height) * 0.005 * Spring.GetConfigFloat("UnitIconScaleUI", 1))
		scale = pixels * math.tan(math.rad(v) * 0.5) / height
		if Spring.IsGUIHidden() and Spring.GetConfigInt("UnitIconsHideWithUI", 0) == 1 then scale = 0 end
	end
	if x == camX and y == camY and z == camZ and rx == rotX and ry == rotY and rz == rotZ
		and v == fov and h == aspectFov and scale == screenScale then return false end
	if scale ~= screenScale or rx ~= rotX or ry ~= rotY or rz ~= rotZ or y ~= camY then
		lastFrame = nil
	end
	screenScale = scale
	if screenScale then dirX, dirY, dirZ = Spring.GetCameraDirection() end
	camX, camY, camZ, rotX, rotY, rotZ, fov, aspectFov = x, y, z, rx, ry, rz, v, h
	return true
end

function widget:DrawWorld()
	if #active == 0 or tooHigh or behind then return end
	local frame = spGetGameFrame()
	if viewChanged() or frame ~= lastFrame then
		refresh(frame)
		lastFrame = frame
	end
	if #visible == 0 then return end

	gl.PushAttrib(GL.ENABLE_BIT + GL.DEPTH_BUFFER_BIT + GL.COLOR_BUFFER_BIT)
	gl.DepthTest(true)
	gl.DepthMask(false)
	gl.Culling(false)
	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
	gl.UseShader(shader)
	local shadows = Spring.HaveShadows()
	local opacity = math.max(0.11, math.min(1, 1 - Spring.GetConfigFloat("UnitTransparency", 0.7)))
	gl.Uniform(drawParams, opacity, shadows and 1 or 0)
	if shadows then gl.Texture(2, "$shadow") end
	for i = 1, #visible do
		local batch = visible[i]
		gl.Texture(0, batch.diffuse)
		gl.Texture(1, batch.material)
		batch.vao:Submit()
	end
	for i = shadows and 2 or 1, 0, -1 do gl.Texture(i, false) end
	gl.UseShader(0)
	gl.PopAttrib()
end

function widget:Initialize()
	if not (gl.GetEngineUniformBufferDef and gl.CreateShader and gl.GetVBO and gl.GetVAO) then
		widgetHandler:RemoveWidget(self)
		return
	end
	self:PlayerChanged()
	if not allyTeam then return end
	local LuaShader = VFS.Include("LuaUI/Widgets/Include/LuaShader.lua")
	local header = "#version 430\n" .. LuaShader.GetEngineUniformBufferDefs()
	local path = "LuaUI/Widgets/Shaders/ghostRadar."
	shader = gl.CreateShader({
		vertex = header .. LuaShader.GetQuaternionDefs() .. assert(VFS.LoadFile(path .. "vert.glsl")),
		fragment = header .. assert(VFS.LoadFile(path .. "frag.glsl")),
	})
	if not shader then error(gl.GetShaderLog()) end
	drawParams = gl.GetUniformLocation(shader, "drawParams")
	vertices = assert(gl.GetVBO(GL.ARRAY_BUFFER, false))
	indices = assert(gl.GetVBO(GL.ELEMENT_ARRAY_BUFFER, false))
	vertices:ModelsVBO()
	indices:ModelsVBO()
	widgetHandler:RegisterGlobal("DrawManager_ghost", function(high, _, lagging)
		tooHigh, behind = high, lagging
	end)
end

function widget:Shutdown()
	widgetHandler:DeregisterGlobal("DrawManager_ghost")
	for _, batch in pairs(byTexture) do releaseBatch(batch) end
	if vertices then vertices:Delete() end
	if indices then indices:Delete() end
	if shader then gl.DeleteShader(shader) end
end
