function widget:GetInfo()
	-- Based on Custom Formations by jK and gunblob. Box formation by Silver.
	return {
		name = "CustomFormations3",
		desc = "Draw a formation with RMB. Ctrl+Alt+RMB forces movement. Space+RMB draws a box.",
		author = "Niobium",
		version = "v4.4",
		date = "April, 2013",
		license = "GNU GPL, v2 or later",
		layer = 10000,
		enabled = true,
		handler = true,
	}
end

local CMD_FORCE_MOVE = VFS.Include("LuaRules/Configs/customcmds.lua", nil, VFS.GAME).FORCE_MOVE
local CMD_SETTARGET, CMD_JUMP = 34923, 38521
local SPACE = 32
local minPathSpacingSq = 50 * 50
local minFormationLength = 20
local exactMatchLimit = 24
local mapX, mapZ = Game.mapSizeX, Game.mapSizeZ
local miniMapProxy = Spring.GetConfigInt("MiniMapFullProxy", 0) == 1
local min, max, floor, ceil, sqrt = math.min, math.max, math.floor, math.ceil, math.sqrt
local GetGroundHeight = Spring.GetGroundHeight
local GetUnitPosition = Spring.GetUnitPosition
local GetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local FindUnitCmdDesc = Spring.FindUnitCmdDesc
local TraceScreenRay = Spring.TraceScreenRay
local glVertex, glTexCoord = gl.Vertex, gl.TexCoord

local formationCmds = {
	[CMD.MOVE] = true, [CMD.FIGHT] = true, [CMD.ATTACK] = true, [CMD.PATROL] = true,
	[CMD.UNLOAD_UNIT] = true, [CMD_SETTARGET] = true, [CMD_JUMP] = true, [CMD_FORCE_MOVE] = true,
}
local positionCmds = {
	[CMD.RECLAIM] = true, [CMD.RESURRECT] = true, [CMD.CAPTURE] = true, [CMD.REPAIR] = true,
	[CMD.MANUALFIRE] = true, [CMD.UNLOAD_UNITS] = true, [CMD.LOAD_UNITS] = true,
	[CMD.GUARD] = true, [CMD.AREA_ATTACK] = true,
}
local overrideCmds = {
	[CMD.GUARD] = CMD.MOVE, [CMD.ATTACK] = CMD.ATTACK, [CMD_SETTARGET] = CMD_SETTARGET,
}
local colors = {
	[CMD.MOVE] = {0.5, 1, 0.5}, [CMD.ATTACK] = {1, 0.2, 0.2},
	[CMD.UNLOAD_UNIT] = {1, 1, 0}, [CMD_SETTARGET] = {1, 0.7, 0},
	[CMD_FORCE_MOVE] = {0.5, 0.1, 0.8},
}
local defaultColor = {0.5, 0.5, 1}
local drag, fading

-- Match queued formations from the last positional order, without copying
-- every command and all its parameters for every selected unit.
local function queuedPosition(id)
	local index = -1
	while true do
		local cmd, _, _, x, y, z = GetUnitCurrentCommand(id, index)
		if not cmd then return GetUnitPosition(id) end
		if cmd < 0 or formationCmds[cmd] or positionCmds[cmd] then
			if z then return x, y, z end
			if x and not y then
				local tx, ty, tz
				if x >= Game.maxUnits then
					tx, ty, tz = Spring.GetFeaturePosition(x - Game.maxUnits)
				else
					tx, ty, tz = GetUnitPosition(x)
				end
				if tx then return tx, ty, tz end
			end
		end
		index = index - 1
	end
end

local function executingUnits(cmd)
	local units = Spring.GetSelectedUnits()
	local n = 0
	for i = 1, #units do
		local id = units[i]
		local canExecute
		if cmd == CMD.UNLOAD_UNIT then
			local cargo = Spring.GetUnitIsTransporting(id)
			canExecute = cargo and #cargo > 0
		else
			canExecute = FindUnitCmdDesc(id, cmd) ~= nil
		end
		if canExecute then
			n = n + 1
			units[n] = id
		end
	end
	for i = n + 1, #units do units[i] = nil end
	return units
end

-- Keep minimum total travel distance for small selections. In this Hungarian
-- assignment, column j is the j-th destination, and column 0 starts each search.
local function matchSmall(units, targets, position)
	local cost, rowCost, colCost, owner = {}, {}, {[0] = 0}, {}
	local n = #units
	for i = 1, n do
		local x, _, z = position(units[i])
		local row = {}
		for j = 1, n do
			local dx, dz = x - targets[j][1], z - targets[j][3]
			row[j] = floor(sqrt(dx * dx + dz * dz) + 0.5)
		end
		cost[i], rowCost[i], colCost[i] = row, 0, 0
	end
	for i = 1, n do
		local used, slack, previous = {}, {}, {}
		local j = 0
		owner[0] = i
		repeat
			used[j] = true
			local row = owner[j]
			local delta, nextCol = math.huge, nil
			for k = 1, n do
				if not used[k] then
					local d = cost[row][k] - rowCost[row] - colCost[k]
					if not slack[k] or d < slack[k] then
						slack[k], previous[k] = d, j
					end
					if slack[k] < delta then delta, nextCol = slack[k], k end
				end
			end
			for k = 0, n do
				if used[k] then
					rowCost[owner[k]] = rowCost[owner[k]] + delta
					colCost[k] = colCost[k] - delta
				else
					slack[k] = slack[k] - delta
				end
			end
			j = nextCol
		until not owner[j]
		repeat
			owner[j] = owner[previous[j]]
			j = previous[j]
		until j == 0
	end
	for i = 1, n do owner[i] = units[owner[i]] end
	owner[0] = nil
	return owner
end

local function farthest(points, origin)
	local best, dist = origin, 0
	for i = 1, #points do
		local p = points[i]
		local dx, dz = p[1] - origin[1], p[3] - origin[3]
		local d = dx * dx + dz * dz
		if d > dist then best, dist = p, d end
	end
	return best
end

-- Sort just the numeric keys in Lua's native sort. Equal projections are
-- common in ranks of units, so keep a chain of their original indices.
local function sortAlong(items, dx, dz, position)
	local keys, head, previous = {}, {}, {}
	for i = 1, #items do
		local item = items[i]
		local x, z
		if position then
			local px, _, pz = position(item)
			x, z = px, pz
		else
			x, z = item[1], item[3]
		end
		local key = x * dx + z * dz
		keys[i] = key
		if head[key] then previous[i] = head[key] end
		head[key] = i
	end
	table.sort(keys)
	for i = #items, 1, -1 do
		local key = keys[i]
		local index = head[key]
		keys[i] = items[index]
		head[key] = previous[index]
	end
	return keys
end

-- Two passes over the drawn vertices give the formation axis, even for
-- closed curves. A straight or gently bent line is already ordered along it.
local function matchLarge(units, targets, points, position)
	local b = farthest(points, points[1])
	local a = farthest(points, b)
	local dx, dz = b[1] - a[1], b[3] - a[3]
	local first, last = points[1], points[#points]
	if (last[1] - first[1]) * dx + (last[3] - first[3]) * dz < 0 then
		dx, dz = -dx, -dz
	end

	for i = 2, #points do
		local p, q = points[i - 1], points[i]
		if (q[1] - p[1]) * dx + (q[3] - p[3]) * dz < 0 then
			targets = sortAlong(targets, dx, dz)
			break
		end
	end
	return sortAlong(units, dx, dz, position), targets
end

-- The preview and the actual orders sample the same polyline by arc length.
local function sampleLine(line, count, preview)
	local points, lengths = line.points, line.lengths
	local spacing = lengths[#points] / (count - 1)
	local targets, segment = {}, 2
	for i = 1, count do
		local d = (i - 1) * spacing
		while segment < #points and d > lengths[segment] do segment = segment + 1 end
		local a, b = points[segment - 1], points[segment]
		local t = min(1, (d - lengths[segment - 1]) / (lengths[segment] - lengths[segment - 1]))
		local x, z = a[1] + t * (b[1] - a[1]), a[3] + t * (b[3] - a[3])
		local y = preview and (a[2] + t * (b[2] - a[2])) or GetGroundHeight(x, z)
		targets[i] = {x, y, z}
	end
	return targets
end

-- Silver's box matrix uses a shuffled, near-square grid inside the drag.
-- A click without a drag centres a grid sized to the largest footprint.
local function boxTargets(units, a, b)
	local n = #units
	local cols = ceil(sqrt(n))
	local rows = ceil(n / cols)
	local x, z = a[1], a[3]
	local width, depth = b[1] - x, b[3] - z
	if width * width + depth * depth < minFormationLength * minFormationLength then
		local spacing = 0
		for defID in pairs(Spring.GetSelectedUnitsCounts()) do
			local ud = UnitDefs[defID]
			if ud and not ud.isImmobile then
				spacing = max(spacing, ud.xsize, ud.zsize)
			end
		end
		spacing = max(24, spacing * 8 + 8)
		width, depth = min(mapX - 1, spacing * (cols - 1)), min(mapZ - 1, spacing * (rows - 1))
		x = max(0, min(mapX - 1 - width, x - width * 0.5))
		z = max(0, min(mapZ - 1 - depth, z - depth * 0.5))
	elseif math.abs(width) < 1 then
		cols, rows = 1, n
	elseif math.abs(depth) < 1 then
		cols, rows = n, 1
	end
	if cols == 1 then x = x + width * 0.5 end
	if rows == 1 then z = z + depth * 0.5 end
	local dx, dz = width / max(1, cols - 1), depth / max(1, rows - 1)
	local random = math.random
	for i = n, 2, -1 do
		local j = random(i)
		units[i], units[j] = units[j], units[i]
	end
	local targets = {}
	for i = 0, n - 1 do
		local tx, tz = x + (i % cols) * dx, z + floor(i / cols) * dz
		targets[i + 1] = {tx, GetGroundHeight(tx, tz), tz}
	end
	return targets
end

local function commandOptions(line, path)
	local alt, ctrl, meta, shift = Spring.GetModKeyState()
	if Spring.GetInvertQueueKey() then shift = not shift end
	if path and line.lastOrder then shift = true end
	-- Space is also the engine's default fake Meta key. The box owns it
	-- for the entire drag, even if Space is released before the button.
	if line.box then meta = false end
	if line.force or line.box then ctrl, alt = false, false end
	if path then alt = false end
	local coded = CMD.OPT_RIGHT
	if alt then coded = coded + CMD.OPT_ALT end
	if ctrl then coded = coded + CMD.OPT_CTRL end
	if meta then coded = coded + CMD.OPT_META end
	if shift then coded = coded + CMD.OPT_SHIFT end
	return {alt = alt, ctrl = ctrl, meta = meta, shift = shift, right = true, coded = coded}
end

local function givePoint(cmd, params, opts)
	if not widgetHandler:CommandNotify(cmd, params, opts) then
		Spring.GiveOrder(cmd, params, opts.coded)
	end
end

local function consumed(listeners, id, cmd, params, opts)
	for i = 1, #listeners do
		if listeners[i]:UnitCommandNotify(id, cmd, params, opts) then return true end
	end
	return false
end

local function sendOrders(units, targets, cmd, opts)
	-- UnitCommandNotify is an optional widget hook. Discover listeners once.
	local listeners = {}
	for _, w in ipairs(widgetHandler.widgets) do
		if w.UnitCommandNotify then listeners[#listeners + 1] = w end
	end
	-- Recoil drops packets larger than 8192 bytes. A homogeneous pair
	-- takes 14 bytes for a position or 26 bytes for an inserted order.
	local limit = opts.meta and 256 or 512
	local orderID = opts.meta and CMD.INSERT or cmd
	local orderOpts = opts.meta and {coded = CMD.OPT_ALT, alt = true} or opts
	local ids, orders, count = {}, {}, 0
	for i = 1, #units do
		local id, p = units[i], targets[i]
		if opts.meta then p = {0, cmd, opts.coded, p[1], p[2], p[3]} end
		if #listeners == 0 or not consumed(listeners, id, orderID, p, orderOpts) then
			count = count + 1
			ids[count] = id
			-- Recoil copies a batch before returning, so only the positions
			-- change for subsequent batches of the same formation.
			if orders[count] then
				orders[count][2] = p
			else
				orders[count] = {orderID, p, orderOpts.coded}
			end
			if count == limit then
				Spring.GiveOrderArrayToUnitArray(ids, orders, true)
				count = 0
			end
		end
	end
	if count > 0 then
		for i = count + 1, #ids do ids[i], orders[i] = nil, nil end
		Spring.GiveOrderArrayToUnitArray(ids, orders, true)
	end
end

local function giveFormation(line, opts)
	local units = executingUnits(line.cmd)
	local n = #units
	if n == 0 then return end
	local points = line.points
	local targets
	if line.box then
		targets = boxTargets(units, points[1], points[2] or points[1])
	elseif n == 1 then
		targets = {points[#points]}
	else
		targets = sampleLine(line, n, false)
		local position = opts.shift and not opts.meta and queuedPosition or GetUnitPosition
		if n <= exactMatchLimit then
			units = matchSmall(units, targets, position)
		else
			units, targets = matchLarge(units, targets, points, position)
		end
	end
	sendOrders(units, targets, line.cmd, opts)
	Spring.SetActiveCommand(0)
end

local function targetAt(x, y, minimap)
	local kind, id = TraceScreenRay(x, y, false, minimap)
	if kind == "unit" then return id end
	if kind == "feature" then return id + Game.maxUnits end
end

local function groundAt(x, y, minimap)
	if minimap and not Spring.IsAboveMiniMap(x, y) then return end
	local kind, pos = TraceScreenRay(x, y, true, minimap)
	if kind == "ground" and pos[1] >= 0 and pos[1] <= mapX - 1
			and pos[3] >= 0 and pos[3] <= mapZ - 1 then
		-- World traces also include the intersection with the horizontal plane.
		pos[4], pos[5], pos[6] = nil, nil, nil
		return pos
	end
end

local function addPoint(line, pos)
	if line.box then
		line.points[2] = pos
		return true
	end
	local n = #line.points
	local prev = line.points[n]
	local dx, dz = pos[1] - prev[1], pos[3] - prev[3]
	local length = line.lengths[n] + sqrt(dx * dx + dz * dz)
	if length <= line.lengths[n] then return false end
	line.points[n + 1], line.lengths[n + 1] = pos, length
	line.preview = nil
	return true
end

local function stopDrawing()
	drag = nil
	widgetHandler:RemoveWidgetCallIn("DrawWorld", widget)
	if not fading then widgetHandler:RemoveWidgetCallIn("DrawInMiniMap", widget) end
end

function widget:Initialize()
	stopDrawing()
	widgetHandler:RemoveWidgetCallIn("Update", self)
end

function widget:MousePress(mx, my, button)
	if drag then stopDrawing() end
	if button ~= 3 or Spring.GetSelectedUnitsCount() == 0 then return false end
	local minimap = Spring.IsAboveMiniMap(mx, my)
	if minimap and not miniMapProxy then return false end
	local alt, ctrl = Spring.GetModKeyState()
	local force = alt and ctrl
	local box = not force and Spring.GetKeyState(SPACE)
	local cmd, original, target
	if force then
		cmd = CMD_FORCE_MOVE
	elseif box then
		cmd = CMD.MOVE
	else
		local _, active = Spring.GetActiveCommand()
		cmd = active
		if not cmd then
			local _, default = Spring.GetDefaultCommand()
			cmd = default
			if overrideCmds[cmd] then
				target = targetAt(mx, my, minimap)
				if not target then return false end
				original, cmd = cmd, overrideCmds[cmd]
			end
		end
		if cmd == CMD.UNLOAD_UNITS then cmd = CMD.UNLOAD_UNIT end
		if not formationCmds[cmd] then return false end
	end
	local pos = groundAt(mx, my, minimap)
	if not pos then return false end
	drag = {
		cmd = cmd, original = original, target = target, minimap = minimap,
		box = box, force = force, points = {pos}, lengths = {0}, mouseDist = 0,
		path = not box and not original and (Spring.GetSelectedUnitsCount() == 1 or (alt and not force)),
	}
	return true
end

function widget:MouseMove(mx, my, dx, dy)
	local line = drag
	if not line then return false end
	if line.minimap then
		line.mouseDist = line.mouseDist + dx * dx + dy * dy
		if line.mouseDist < 5 then return false end
		line.mouseDist = 0
	end
	local pos = groundAt(mx, my, line.minimap)
	if not pos then return false end
	local firstMove = not line.points[2]
	if not addPoint(line, pos) then return false end
	if firstMove then
		widgetHandler:UpdateWidgetCallIn("DrawInMiniMap", self)
		widgetHandler:UpdateWidgetCallIn("DrawWorld", self)
	end
	if line.path then
		local last = line.lastOrder
		if last then
			local x, z = last[1] - pos[1], last[3] - pos[3]
			if x * x + z * z <= minPathSpacingSq then return false end
		end
		givePoint(line.cmd, pos, commandOptions(line, true))
		line.lastOrder = pos
	end
	return true
end

function widget:MouseRelease(mx, my, button)
	local line = drag
	if not line or button ~= 3 then return false end
	local pos = groundAt(mx, my, line.minimap)
	if pos then addPoint(line, pos) end
	local opts = commandOptions(line)
	local cmd = line.cmd
	if not line.lastOrder then
		if line.original and targetAt(mx, my, line.minimap) == line.target then
			givePoint(line.original, {line.target}, opts)
		elseif line.box or line.lengths[#line.points] >= minFormationLength then
			giveFormation(line, opts)
		else
			local target = overrideCmds[cmd] and targetAt(mx, my, line.minimap)
			if target then
				givePoint(cmd, {target}, opts)
			elseif cmd == CMD.MOVE or cmd == CMD_FORCE_MOVE or cmd == CMD_JUMP then
				givePoint(cmd, line.points[1], opts)
			else
				Spring.SetActiveCommand(0)
			end
		end
	end
	if #line.points > 1 then
		fading, line.alpha, line.preview = line, 1, nil
		widgetHandler:UpdateWidgetCallIn("DrawInMiniMap", self)
		widgetHandler:UpdateWidgetCallIn("Update", self)
	end
	stopDrawing()
	return true
end

-- Preview only while dragging. Batch the soft dots into one draw and don't
-- redraw thousands of overlapping dots when the line is shorter than that.
local function drawDots(points, radius)
	for i = 1, #points do
		local p = points[i]
		local x, y, z = p[1], p[2], p[3]
		glTexCoord(0, 0)
		glVertex(x - radius, y, z - radius)
		glTexCoord(0, 1)
		glVertex(x - radius, y, z + radius)
		glTexCoord(1, 1)
		glVertex(x + radius, y, z + radius)
		glTexCoord(1, 0)
		glVertex(x + radius, y, z - radius)
	end
end

function widget:DrawWorld()
	local line = drag
	if not line or not line.points[2] then return end
	local a, b = line.points[1], line.points[2]
	if line.box then
		gl.Color(0, 1, 0, 0.5)
		gl.DrawGroundQuad(min(a[1], b[1]), min(a[3], b[3]), max(a[1], b[1]), max(a[3], b[3]))
	else
		local x, y, z = Spring.GetCameraPosition()
		x, y, z = x - a[1], y - a[2], z - a[3]
		local radius = sqrt(max(6, sqrt(x*x + y*y + z*z)) * 0.1)
		local length = line.lengths[#line.points]
		local count = min(Spring.GetSelectedUnitsCount(), max(2, ceil(length / radius) + 1))
		if count < 2 then return end
		if not line.preview or #line.preview ~= count then
			line.preview = sampleLine(line, count, true)
		end
		gl.Color(colors[line.cmd] or defaultColor)
		gl.Texture("LuaUI/Images/glow.dds")
		gl.BeginEnd(GL.QUADS, drawDots, line.preview, radius)
		gl.Texture(false)
	end
	gl.Color(1, 1, 1, 1)
end

local function miniMapVertices(line)
	local points = line.points
	if line.box then
		local x, z = points[1][1], points[1][3]
		local x2, z2 = points[2][1], points[2][3]
		glVertex(x, z, 1)
		glVertex(x2, z, 1)
		glVertex(x2, z2, 1)
		glVertex(x, z2, 1)
		glVertex(x, z, 1)
	else
		for i = 1, #points do glVertex(points[i][1], points[i][3], 1) end
	end
end

local function miniMapLine(line)
	if not line or not line.points[2] then return end
	local color = colors[line.cmd] or defaultColor
	gl.Color(color[1], color[2], color[3], line.alpha or 1)
	gl.BeginEnd(GL.LINE_STRIP, miniMapVertices, line)
end

function widget:DrawInMiniMap()
	gl.PushMatrix()
	gl.LoadIdentity()
	gl.Translate(0, 1, 0)
	gl.Scale(1 / mapX, -1 / mapZ, 1)
	gl.LineStipple(1, 4369)
	gl.LineWidth(2)
	miniMapLine(drag)
	miniMapLine(fading)
	gl.LineWidth(1)
	gl.LineStipple(false)
	gl.Color(1, 1, 1, 1)
	gl.PopMatrix()
end

function widget:Update(dt)
	fading.alpha = fading.alpha - dt * 2
	if fading.alpha <= 0 then
		fading = nil
		widgetHandler:RemoveWidgetCallIn("Update", self)
		if not drag then widgetHandler:RemoveWidgetCallIn("DrawInMiniMap", self) end
	end
end
