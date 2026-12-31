function widget:GetInfo()
	return {
		name = "Commands FX",
		desc = "Shows commands given by allies",
		author = "Floris (bluestone helped optimizing)",
		date = "20 may 2015",
		license = "GNU GPL, v2 or later",
		layer = 2,
		enabled = true,
	}
end

local CMD_RAW_MOVE = 39812
local CMD_FORCE_MOVE = VFS.Include("LuaRules/Configs/customcmds.lua", nil, VFS.GAME).FORCE_MOVE
local BUILD = -1

local colors = {
	[CMD.ATTACK] = { 1.00, 0.20, 0.20, 0.30 },
	[CMD.CAPTURE] = { 1.00, 1.00, 0.30, 0.30 },
	[CMD.FIGHT] = { 0.30, 0.50, 1.00, 0.25 },
	[CMD.GUARD] = { 0.10, 0.10, 0.50, 0.25 },
	[CMD.LOAD_ONTO] = { 0.30, 1.00, 1.00, 0.25 },
	[CMD.LOAD_UNITS] = { 0.30, 1.00, 1.00, 0.30 },
	[CMD.MANUALFIRE] = { 1.00, 0.00, 0.00, 0.30 },
	[CMD.MOVE] = { 0.00, 1.00, 0.00, 0.25 },
	[CMD_FORCE_MOVE] = { 0.50, 0.10, 0.80, 0.25 },
	[CMD_RAW_MOVE] = { 0.00, 1.00, 0.00, 0.25 },
	[CMD.PATROL] = { 0.10, 0.10, 1.00, 0.25 },
	[CMD.RECLAIM] = { 1.00, 0.20, 1.00, 0.4 },
	[CMD.REPAIR] = { 0.30, 1.00, 1.00, 0.4 },
	[CMD.RESURRECT] = { 0.20, 0.60, 1.00, 0.25 },
	[CMD.UNLOAD_UNIT] = { 1.00, 1.00, 0.00, 0.25 },
	[CMD.UNLOAD_UNITS] = { 1.00, 1.00, 0.00, 0.25 },
	[BUILD] = { 0.00, 1.00, 0.00, 0.25 },
}

local enabledTeams = {}
local GaiaTeamID = Spring.GetGaiaTeamID()
local myTeamID = Spring.GetMyTeamID()
local mySpec = Spring.GetSpectatingState()
local filterOwn, filterAIteams = false, true
local opacity = 1
local hidden, chobbyInterface = false, false
local duration, lineOpacity = 1.2, 0.85
local maxEffects, maxLines, maxQueue = 850, 500, 35
local lineImg = ":n:LuaUI/Images/commandsfx/line.dds"
local mapX, mapZ = Game.mapSizeX, Game.mapSizeZ
local featureOffset = Game.maxUnits
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetFeaturePosition = Spring.GetFeaturePosition
local spLoadCmdColorsConfig = Spring.LoadCmdColorsConfig
local glUnitShape = gl.UnitShape

local isCritter, ignoreUnits = {}, {}
for id, def in pairs(UnitDefs) do
	if def.name:find("critter_", 1, true) then isCritter[id] = true end
	if def.customParams.nohealthbars then ignoreUnits[id] = true end
end

local lineShader, lineVBO, lineVAO, viewProjection, animation
local function initLines()
	local path = "LuaUI/Widgets/Shaders/commandsFX."
	lineShader = gl.CreateShader({
		vertex = assert(VFS.LoadFile(path .. "vert.glsl")),
		fragment = assert(VFS.LoadFile(path .. "frag.glsl")),
	})
	if not lineShader then error(gl.GetShaderLog()) end
	viewProjection = gl.GetUniformLocation(lineShader, "viewProjection")
	animation = gl.GetUniformLocation(lineShader, "animation")
	lineVBO = assert(gl.GetVBO(GL.ARRAY_BUFFER, true))
	-- Finish the last visible queue even when it crosses the line budget.
	lineVBO:Define(maxLines + maxQueue - 1, {
		{id = 0, name = "originTime", size = 4},
		{id = 1, name = "destination", size = 3},
		{id = 2, name = "lineColor", size = 4},
	})
	lineVAO = assert(gl.GetVAO())
	lineVAO:AttachInstanceBuffer(lineVBO)
end

local function setCmdLineColors(alpha)
	spLoadCmdColorsConfig('move        0.5  1.0  0.5  ' .. alpha)
	spLoadCmdColorsConfig('attack      1.0  0.2  0.2  ' .. alpha)
	spLoadCmdColorsConfig('fight       0.5  0.5  1.0  ' .. alpha)
	spLoadCmdColorsConfig('wait        0.5  0.5  0.5  ' .. alpha)
	spLoadCmdColorsConfig('build       0.0  1.0  0.0  ' .. alpha)
	spLoadCmdColorsConfig('guard       0.3  0.3  1.0  ' .. alpha)
	spLoadCmdColorsConfig('stop        0.0  0.0  0.0  ' .. alpha)
	spLoadCmdColorsConfig('patrol      0.3  0.3  1.0  ' .. alpha)
	spLoadCmdColorsConfig('capture     1.0  1.0  0.3  ' .. alpha)
	spLoadCmdColorsConfig('repair      0.3  1.0  1.0  ' .. alpha)
	spLoadCmdColorsConfig('reclaim     1.0  0.2  1.0  ' .. alpha)
	spLoadCmdColorsConfig('resurrect   0.2  0.6  1.0  ' .. alpha)
	spLoadCmdColorsConfig('load        0.3  1.0  1.0  ' .. alpha)
	spLoadCmdColorsConfig('unload      1.0  1.0  0.0  ' .. alpha)
	spLoadCmdColorsConfig('deathWatch  0.5  0.5  0.5  ' .. alpha)
end

local function resetEnabledTeams()
	enabledTeams = {}
	local t = Spring.GetTeamList()
	for _, teamID in ipairs(t) do
		if not filterAIteams or not select(4, Spring.GetTeamInfo(teamID, false)) then
			enabledTeams[teamID] = true
		end
	end
end

function widget:Initialize()
	local ok, err = pcall(initLines)
	if not ok then
		Spring.Echo("Commands FX initialization failed", err)
		widgetHandler:RemoveWidget(self)
		return
	end
	spLoadCmdColorsConfig('queueIconScale  0.66 ')
	spLoadCmdColorsConfig('queueIconAlpha  0.5 ')

	setCmdLineColors(0.5)
	resetEnabledTeams()

	WG.commandsfx = {}
	WG.commandsfx.getOpacity = function()
		return opacity
	end
	WG.commandsfx.setOpacity = function(value)
		opacity = value
	end
	WG.commandsfx.getFilterAI = function()
		return filterAIteams
	end
	WG.commandsfx.setFilterAI = function(value)
		filterAIteams = value
		resetEnabledTeams()
	end
end

function widget:Shutdown()
	if lineVAO then lineVAO:Delete() end
	if lineVBO then lineVBO:Delete() end
	if lineShader then gl.DeleteShader(lineShader) end
	if not WG.commandsfx then return end
	WG.commandsfx = nil
	spLoadCmdColorsConfig('queueIconScale  1 ')
	spLoadCmdColorsConfig('queueIconAlpha  1 ')
	setCmdLineColors(0.7)
end

-- Keep one pending notification per unit. UnitCommand fires before the
-- engine commits the order, so only read the queue during the next update.
local pending, pendingIDs = {}, {}
local active, byUnit = {}, {}
local now, nextUpdate = 0, 0
local dirty = false

local function invalidate(unitID)
	local order = byUnit[unitID]
	if order and (order.queue or order.endpoint ~= nil) then
		order.queue, order.endpoint = nil, nil
		dirty = true
	end
end

function widget:UnitCommand(unitID, unitDefID, teamID, cmdID)
	if pending[unitID] or #pendingIDs >= maxEffects then return end
	if cmdID == CMD.STOP or cmdID == CMD.REMOVE then
		invalidate(unitID)
		return
	end
	if cmdID >= 0 and not colors[cmdID] and cmdID ~= CMD.INSERT then return end
	if (WG.Fog and WG.Fog.HideOrders(teamID)) or not enabledTeams[teamID]
		or (filterOwn and not mySpec and teamID == myTeamID)
		or (teamID == GaiaTeamID and isCritter[unitDefID]) or ignoreUnits[unitDefID] then return end
	local index = #pendingIDs + 1
	pending[unitID], pendingIDs[index] = index, unitID
end

function widget:UnitCmdDone(unitID)
	invalidate(unitID)
end

function widget:UnitDestroyed(unitID)
	pending[unitID] = nil
	if byUnit[unitID] then
		byUnit[unitID] = nil
		dirty = true
	end
end

-- Unit and feature orders can also carry an area after their target ID.
local function endpoint(id, a, b, c, d, radius)
	if not id or not a then return end
	local color = colors[id < 0 and BUILD or id]
	if not color then return end
	local x, y, z, target = a, b, c, nil
	if not c or (radius and (id == CMD.RECLAIM or id == CMD.REPAIR or id == CMD.RESURRECT)) then
		if a >= featureOffset then
			x, y, z = spGetFeaturePosition(a - featureOffset)
		else
			target = a
			x, y, z = spGetUnitPosition(a)
		end
	end
	if not (x and y and z) or x < 0 or x > mapX or z < 0 or z > mapZ then return end
	local cmd = {x = x, y = y, z = z, target = target, color = color}
	if id < 0 then
		cmd.building, cmd.facing = -id, d or 0
		cmd.key = table.concat({-id, x, y, z, cmd.facing}, ":")
	end
	return cmd
end

-- Read scalar parameters instead of asking the engine to allocate nested
-- command, option and parameter tables for every entry in the queue.
local function readQueue(unitID)
	local queue = {}
	for i = 1, maxQueue do
		local id, _, _, a, b, c, d, radius = spGetUnitCurrentCommand(unitID, i)
		if not id then break end
		local cmd = endpoint(id, a, b, c, d, radius)
		if cmd then queue[#queue + 1] = cmd end
	end
	return queue
end

local function isVisible(order)
	if Spring.IsUnitInView(order.unitID) then return true end
	-- An off-screen ally can still issue a command into the camera view.
	-- Cache just the final waypoint until either end becomes visible.
	local last = order.endpoint
	if order.queue then
		last = order.queue[#order.queue]
	elseif last == nil then
		local id, _, _, a, b, c, d, radius = spGetUnitCurrentCommand(order.unitID, -1)
		last = endpoint(id, a, b, c, d, radius) or false
		order.endpoint = last
	end
	if not last then return false end
	local x, y, z = last.x, last.y, last.z
	if last.target then x, y, z = spGetUnitPosition(last.target) end
	return x and Spring.IsSphereInView(x, y, z, 1)
end

local function updateOrders()
	-- New orders take priority over older effects, even during repeated mass moves.
	if #pendingIDs > 0 then
		local list, index = {}, {}
		for i = 1, #pendingIDs do
			local id = pendingIDs[i]
			if pending[id] == i then
				local order = {unitID = id, start = now}
				list[#list + 1], index[id] = order, order
			end
		end
		for i = 1, #active do
			if #list >= maxEffects then break end
			local order = active[i]
			local id = order.unitID
			if byUnit[id] and not pending[id] and now - order.start < duration then
				list[#list + 1], index[id] = order, order
			end
		end
		active, byUnit = list, index
		pending, pendingIDs = {}, {}
		dirty = true
	else
		-- Oldest effects are at the tail.
		for i = #active, 1, -1 do
			local order = active[i]
			if now - order.start < duration then break end
			byUnit[order.unitID], active[i] = nil, nil
			dirty = true
		end
	end
end

local lineData, moving, previews = {}, {}, {}
local lineCount, movingCount, previewCount = 0, 0, 0
local stride = 11 -- origin.xyz, start time, destination.xyz, color.rgba

local function trackPosition(id, offset, nextOffset, owner)
	movingCount = movingCount + 1
	local point = moving[movingCount] or {}
	point.id, point.offset, point.nextOffset, point.owner = id, offset, nextOffset, owner
	moving[movingCount] = point
end

local function rebuildLines(visible)
	local groups = {}
	lineCount, movingCount, previewCount = 0, 0, 0
	for i = 1, #visible do
		local order = visible[i]
		local q = order.queue
		trackPosition(order.unitID, lineCount * stride)
		local x, y, z = q[1].x, q[1].y, q[1].z
		for j = 1, #q do
			local cmd = q[j]
			local k = lineCount * stride
			local color = cmd.color
			lineData[k+1], lineData[k+2], lineData[k+3], lineData[k+4] = x, y, z, order.start
			x, y, z = cmd.x, cmd.y, cmd.z
			lineData[k+5], lineData[k+6], lineData[k+7] = x, y, z
			lineData[k+8], lineData[k+9], lineData[k+10], lineData[k+11] = color[1], color[2], color[3], color[4]
			lineCount = lineCount + 1
			if cmd.target then
				trackPosition(cmd.target, k + 4, j < #q and k + stride, order.unitID)
			elseif cmd.building then
				local preview = groups[cmd.key]
				if not preview then
					preview = {cmd = cmd, start = order.start, count = 0}
					groups[cmd.key] = preview
					previewCount = previewCount + 1
					previews[previewCount] = preview
				end
				preview.count = preview.count + 1
			end
		end
	end
	-- Combine overlapping previews once. Cap their peak opacity so the
	-- terrain stays visible, then apply the normal fade during drawing.
	for i = 1, previewCount do
		local preview = previews[i]
		local alpha = 2 * lineOpacity * preview.cmd.color[4]
		preview.alpha = math.min(0.85, 1 - (1 - alpha) ^ preview.count)
	end
end

local visible = {}
local function updateVisible()
	local count, lines = 0, 0
	for i = 1, #active do
		local order = active[i]
		local id = order.unitID
		if byUnit[id] and isVisible(order) then
			if not order.queue then
				order.queue = readQueue(id)
			end
			local size = #order.queue
			if size > 0 then
				count = count + 1
				if visible[count] ~= order then dirty = true end
				visible[count] = order
				lines = lines + size
				if lines >= maxLines then break end
			end
		end
	end
	if #visible ~= count then dirty = true end
	for i = #visible, count+1, -1 do visible[i] = nil end
	if dirty then
		rebuildLines(visible)
		dirty = false
	end
end

function widget:Update(dt)
	now = now + dt
	if now < nextUpdate then return end
	nextUpdate = now + 0.1
	local hide = Spring.GetGameFrame() < 100
	if hide ~= hidden then
		hidden = hide
		spLoadCmdColorsConfig(hidden and "queueIconAlpha 0" or "queueIconAlpha 0.5")
		setCmdLineColors(hidden and 0 or 0.5)
	end
	if #active == 0 and #pendingIDs == 0 then return end
	updateOrders()
	updateVisible()
end

function widget:DrawWorldPreUnit()
	if lineCount == 0 or hidden or chobbyInterface or Spring.IsGUIHidden() then return end

	-- Only unit endpoints move between updates. Preserve both sides of a
	-- shared waypoint so that chains follow moving targets without gaps.
	for i = 1, movingCount do
		local p = moving[i]
		local x, y, z = spGetUnitPosition(p.id)
		if x then
			local k = p.offset
			lineData[k+1], lineData[k+2], lineData[k+3] = x, y, z
			k = p.nextOffset
			if k then
				lineData[k+1], lineData[k+2], lineData[k+3] = x, y, z
			end
		elseif p.owner then
			invalidate(p.owner)
		end
	end

	gl.DepthTest(false)
	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
	lineVBO:Upload(lineData, -1, 0, 1, lineCount * stride)
	gl.Texture(0, lineImg)
	gl.UseShader(lineShader)
	gl.UniformMatrix(viewProjection, "viewprojection")
	gl.Uniform(animation, now, 1 / duration, opacity * lineOpacity * 2)
	lineVAO:DrawArrays(GL.TRIANGLE_STRIP, 4, 0, lineCount)
	gl.UseShader(0)
	gl.Texture(0, false)

	for i = 1, previewCount do
		local preview = previews[i]
		local cmd = preview.cmd
		local color = cmd.color
		local fade = 1 - (now - preview.start) / duration
		if fade > 0 then
			gl.Color(color[1], color[2], color[3], preview.alpha * opacity * fade)
			gl.PushMatrix()
			gl.Translate(cmd.x, cmd.y + 1, cmd.z)
			gl.Rotate(90 * cmd.facing, 0, 1, 0)
			glUnitShape(cmd.building, myTeamID, true, false, false)
			gl.PopMatrix()
		end
	end
	gl.Color(1, 1, 1, 1)
end

function widget:PlayerChanged()
	if WG.Fog then
		-- Effects queued under the previous view can include unrestricted bot orders.
		pending, pendingIDs, active, byUnit, visible = {}, {}, {}, {}, {}
		lineCount, movingCount, previewCount = 0, 0, 0
	end
	myTeamID = Spring.GetMyTeamID()
	mySpec = Spring.GetSpectatingState()
end

function widget:RecvLuaMsg(msg, playerID)
	if msg:sub(1, 18) == 'LobbyOverlayActive' then
		chobbyInterface = (msg:sub(1, 19) == 'LobbyOverlayActive1')
	end
end

function widget:GetConfigData(data)
	return { opacity = opacity, filterAIteams = filterAIteams, filterOwn = filterOwn}
end

function widget:SetConfigData(data)
	if data.opacity ~= nil then
		opacity = data.opacity
	end
	if data.filterAIteams ~= nil then
		filterAIteams = data.filterAIteams
	end
	if data.filterOwn ~= nil then
		filterOwn = data.filterOwn
	end
end
