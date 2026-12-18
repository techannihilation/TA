function widget:GetInfo()
	return {
		version = "9",
		name = "Red Build/Order Menu",
		desc = "Classic command and construction panel",
		author = "Regret, TechA contributors",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = true,
		handler = true, -- dispatch custom LuaUI orders from the engine layout callback
	}
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
local glColor, glRect = gl.Color, gl.Rect
local COLUMNS = 5
local WIDTH, MARGIN, GAP = 194, 4, 2
local ARROW_CENTER, ARROW_HALF = 17, 11
local TOP, BOTTOM = 128, 80
local MORPH, STOP_MORPH, MAX_MORPH = 31410, 32410, 250
local orders = {capacity = 20, page = 1, commands = {}}
local builds = {capacity = 30, page = 1, commands = {}}
local screenW, screenH, scale
local left, top, width, height = 0, 0, 0, 0
local offsetX, offsetY = 0, 0
local dragX, dragY
local cells, byID = {}, {}
local pending, dirty = true, true
local deck, previous = {}, {}
local hovered
local oldUnitpics = false
local inactive = {0.58, 0.62, 0.64, 1}
local yellow = {1, 0.80, 0.39, 1}
local attack = {1, 0.79, 0.64, 1}
local idleText = "Middle-drag to move the command panel"

local function round(x)
	return floor(x + 0.5)
end

-- Some engine-added action parameters are @@-prefixed strings.
local function stripPrefix(value)
	if type(value) == "string" and value:sub(1, 2) == "@@" then
		return value:sub(3)
	end
	return value
end

local function isMorph(id)
	return id >= MORPH and id <= MORPH + MAX_MORPH
end

local function isMorphStop(id)
	return id >= STOP_MORPH and id <= STOP_MORPH + MAX_MORPH
end

-- Keep engine build order and state buttons first, then the remaining orders.
-- The hidden IDs are the duplicate load command, self-destruct and special waits.
local hidden = {[76]=true, [65]=true, [9]=true, [8]=true, [7]=true, [6]=true}
local terraform = {[39734]=true, [39735]=true, [39736]=true, [39738]=true, [39739]=true}
local function readCommands()
	local build, modes, actions = {}, {}, {}
	local areaMex, firstTerraform
	local morphCount = 0
	for _, cmd in ipairs(Spring.GetActiveCmdDescs() or {}) do
		local kind, action, id = cmd.type, cmd.action, cmd.id
		if action and not hidden[id] and kind ~= 21 and kind ~= 18 and kind ~= 17 then
			if kind == 20 or action:sub(1, 10) == "buildunit_" then
				build[#build+1] = cmd
			elseif kind == 5 then
				modes[#modes+1] = cmd
			else
				actions[#actions+1] = cmd
				if isMorph(id) then morphCount = morphCount + 1 end
				if id == 10100 then areaMex = #actions end
				if terraform[id] and not firstTerraform then firstTerraform = #actions end
			end
		end
	end
	if orders.multiMorph ~= (morphCount > 1) then
		orders.multiMorph = morphCount > 1
		dirty = true
	end
	if areaMex and firstTerraform and areaMex > firstTerraform then
		table.insert(actions, firstTerraform, table.remove(actions, areaMex))
	end
	for i = 1, #actions do modes[#modes+1] = actions[i] end
	return build, modes
end

-- Layout can be requested repeatedly for an unchanged selection. Compare only
-- what is painted. Keep the latest full descriptors for tooltips and paging.
local function sameFace(a, b)
	if a.id ~= b.id or a.type ~= b.type or a.disabled ~= b.disabled
		or a.texture ~= b.texture or a.name ~= b.name then return false end
	local p, q = a.params, b.params
	if not p or not q then return p == q end
	if p[1] ~= q[1] or #p ~= #q then return false end
	if a.type == 5 then
		local state = tonumber(stripPrefix(p[1]))
		if state then return p[state+2] == q[state+2] end
	end
	return true
end

local function samePage(grid, old)
	if not old or #old ~= #grid.commands then return false end
	for i = grid.offset+1, grid.offset+grid.count do
		if not sameFace(old[i], grid.commands[i]) then return false end
	end
	return true
end

local function updatePage(grid, commands)
	local old = grid.commands
	grid.commands = commands
	grid.pages = max(1, ceil(#commands / grid.capacity))
	if grid.page > grid.pages then grid.page = 1 end
	grid.offset = (grid.page - 1) * grid.capacity
	grid.count = min(#commands - grid.offset, grid.capacity)
	-- Keep the arrows and the build palette in place on short order pages.
	grid.rows = ceil(min(#commands, grid.capacity) / COLUMNS)
	grid.showPager = grid.pages > 1 or (grid == builds and orders.pages == 1 and grid.count > 0)
	dirty = dirty or not samePage(grid, old)
end

local function positionDeck()
	left = max(0, min(screenW - width, round(offsetX * scale)))
	top = min(screenH, max(height, screenH - round((TOP + offsetY) * scale)))
end

-- Cells share one set of bounds for drawing, hit testing and highlighting.
-- Coordinates are relative to the deck's top left, with positive Y upwards.
local function addCell(grid, index, x1, y1, x2, y2, pageDelta)
	local cell = {
		grid = grid, index = index, pageDelta = pageDelta,
		x1 = round(x1), y1 = round(y1), x2 = round(x2), y2 = round(y2),
	}
	cells[#cells+1] = cell
	if index then byID[grid.commands[index].id] = cell end
end

local function placePager(grid, y)
	local half = ARROW_HALF * scale
	grid.pagerY = round(y - half)
	local bottom = y - 2 * half
	if grid.pages > 1 then
		local center = ARROW_CENTER * scale
		addCell(grid, nil, center-half, bottom, center+half, y, -1)
		addCell(grid, nil, width-center-half, bottom, width-center+half, y, 1)
	end
	return bottom
end

local function placeRows(grid, y, rowHeight)
	local step = (WIDTH - 2*MARGIN + GAP) / COLUMNS
	-- Keep the pitch and command buttons unchanged. Share the freed gutter
	-- equally between adjacent portraits, including their hit targets.
	local extra = grid == builds and GAP * (1 - ui.iconFrame) * scale / 2 or 0
	for i = 1, grid.count do
		local x = (MARGIN + (i-1) % COLUMNS * step) * scale
		local rowTop = y - floor((i-1) / COLUMNS) * rowHeight * scale
		-- Never expand the first row into the pager above it.
		local extraTop = i > COLUMNS and extra or 0
		addCell(grid, grid.offset+i, x-extra, rowTop-(rowHeight-GAP)*scale-extra,
			x+(step-GAP)*scale+extra, rowTop+extraTop)
	end
	return y - grid.rows * rowHeight * scale
end

local function layoutDeck()
	cells, byID = {}, {}
	hovered = nil
	width = round(WIDTH * scale)
	local y = -MARGIN * scale
	if orders.count > 0 then
		y = placeRows(orders, y, 30)
		if orders.showPager then y = placePager(orders, y) end
	end
	if builds.count > 0 then
		if builds.showPager then y = placePager(builds, y) end
		-- Preserve six-row menus for large build trees, even at large HUD scales.
		local available = screenH / scale - TOP - BOTTOM - MARGIN + y / scale
		y = placeRows(builds, y, min(36, available / builds.rows))
	end
	height = #cells > 0 and round(MARGIN * scale - y) or 0
	positionDeck()
end

local function changePage(grid, delta)
	if grid.pages <= 1 then return end
	grid.page = (grid.page - 1 + delta) % grid.pages + 1
	dirty = true
	updatePage(grid, grid.commands)
	layoutDeck()
end

local function refreshScale()
	local w, h = widgetHandler:GetViewSizes()
	local s = ui.Scale(w, h)
	if w == screenW and h == screenH and s == scale then return end
	screenW, screenH, scale = w, h, s
	dirty = true
	if orders.count then layoutDeck() end
end

-- Recoil uploads #unitDef and named textures lazily. Resolve only the visible
-- page outside gl.CreateList, or a first-time upload may record a white quad.
local prepared = {}
local function prepareTextures()
	for i = 1, #cells do
		local cell = cells[i]
		if cell.index then
			local cmd = cell.grid.commands[cell.index]
			local texture
			if cell.grid == builds then
				if UnitDefs[-cmd.id] then texture = ui.Icon(-cmd.id) end
			elseif cmd.type ~= 5 and cmd.texture ~= "" and cmd.id ~= CMD.STOCKPILE
				and not isMorphStop(cmd.id) and (orders.multiMorph or not isMorph(cmd.id)) then
				texture = cmd.texture
			end
			if texture and not prepared[texture] then
				prepared[texture] = gl.Texture(texture)
			end
			cell.texture = prepared[texture] and texture
		end
	end
	gl.Texture(false)
end

local function picture(texture, x, y, size, disabled)
	local shade = disabled and 0.45 or 1
	glColor(shade, shade, shade, 1)
	if texture and gl.Texture(texture) then
		gl.TexRect(x - size/2, y - size/2, x + size/2, y + size/2)
		gl.Texture(false)
	end
end

local function drawBuild(cell, command)
	if not UnitDefs[-command.id] then return end
	local x1, y1, x2, y2 = cell.x1, cell.y1, cell.x2, cell.y2
	ui.Button(x1, y1, x2, y2, false, false)
	local w, h = x2-x1, y2-y1
	local pad = scale * ui.iconFrame
	-- Thin the side margins as well. Limit stretching on short six-row pages.
	local side = min(w, h)
	local insetX = pad + max((w-side) * ui.iconFrame, w-side-2*scale) / 2
	local insetY = pad + max((h-side) * ui.iconFrame, h-side-2*scale) / 2
	local shade = command.disabled and 0.45 or 1
	glColor(shade, shade, shade, 1)
	ui.IconRect(cell.texture, x1+insetX, y1+insetY, x2-insetX, y2-insetY)

	-- Prices are in the hover panel. Keep only the live factory queue count.
	local count = command.params and tonumber(stripPrefix(command.params[1]))
	if count and count > 0 then
		local label = "x" .. count
		local font = min(10.5 * scale, (x2-x1-4*scale) / ui.Width(label, 1))
		glColor(ui.accent)
		glRect(x1, y2-10.5*scale, x1+ui.Width(label, font)+4*scale, y2)
		glColor(0.05, 0.06, 0.07, 1)
		ui.Text(label, x1+2*scale, y2-5*scale, font, "v")
	end
end

-- Keep the original Total Annihilation order names on the buttons.
local orderName = {
	["Hold fire"]="Hold Fire", ["Return fire"]="Return Fire", ["Fire at will"]="Fire at Will",
	["Hold pos"]="Hold Position", ["Load units"]="Load", ["Unload units"]="Unload",
	["Set Unit Target"]="Unit target", ["Set Target"]="Set target",
	["Cancel Target"]="Clear target", ["ManualFire"]="D-Gun",
}
local function drawOrder(cell, command)
	local x1, y1, x2, y2 = cell.x1, cell.y1, cell.x2, cell.y2
	ui.Button(x1, y1, x2, y2, false, false)
	local x, y = (x1+x2)/2, (y1+y2)/2
	local label = command.name or ""
	local tint = ui.text
	local size = 11.6 * scale
	local id = command.id
	if command.type == 5 then
		local params = command.params or {}
		local state = tonumber(stripPrefix(params[1]))
		if state and #params > 1 then
			if command.action == "wantcloak" or id == CMD.CLOAK then
				-- Show the requested mode even while temporarily decloaked.
				label = state == 1 and "Cloak On" or "Cloak Off"
			else
				label = stripPrefix(params[state+2] or label)
			end
			local n = #params - 1
			local step = (x2-x1-4*scale) / n
			for i = 1, n do
				if i == state+1 then
					glColor(i == 1 and ui.red or (i == n and ui.green or yellow))
				else
					glColor(0.04, 0.06, 0.07, 1)
				end
				local sx = x1 + 3*scale + (i-1)*step
				glRect(round(sx), round(y1+2*scale), round(sx+step-2*scale), round(y1+4.5*scale))
			end
			y = y + 2.5*scale
			size = 10.2 * scale
		end
	elseif cell.texture then
		-- Multiple morph choices need their distinct target portraits.
		picture(cell.texture, x, y, min(x2-x1, y2-y1), command.disabled)
		return
	elseif isMorph(id) then
		label = "Morph"
	elseif isMorphStop(id) then
		label = "Stop morph"
		tint = ui.red
	elseif id == CMD.STOP then
		tint = ui.red
	elseif id == CMD.ATTACK then
		tint = attack
	end
	label = tostring(label):gsub("\255...", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
	label = orderName[label] or label
	local first, second = label:match("^(%S+) (.+)$")
	local widest = first and max(ui.Width(first, 1), ui.Width(second, 1)) or ui.Width(label, 1)
	size = min(size, (x2-x1-3.5*scale) / max(0.1, widest))
	glColor(command.disabled and inactive or tint)
	if second then
		ui.Text(first, x, y+size*0.46, size, "cv")
		ui.Text(second, x, y-size*0.46, size, "cv")
	else
		ui.Text(label, x, y, size, "cv")
	end
end

local function drawPager(grid)
	local y = grid.pagerY
	local caption = (grid == orders and "Orders  " or "Build  ") .. grid.page .. " / " .. grid.pages
	local size = scale*10.4
	local pad = ui.Width(caption, size)/2 + 6*scale
	glColor(0.35, 0.39, 0.42, 0.9)
	glRect(32*scale, y, width/2-pad, y+1)
	glRect(width/2+pad, y, width-32*scale, y+1)
	glColor(grid.pages > 1 and ui.accent or inactive)
	ui.Text("<", ARROW_CENTER*scale, y, 14*scale, "cv")
	ui.Text(">", width-ARROW_CENTER*scale, y, 14*scale, "cv")
	glColor(ui.text)
	ui.Text(caption, width/2, y, size, "cv")
end

local function drawDeck()
	ui.Panel(0, -height, width, 0)
	if orders.showPager then drawPager(orders) end
	if builds.showPager then drawPager(builds) end
	for i = 1, #cells do
		local cell = cells[i]
		if cell.index then
			local command = cell.grid.commands[cell.index]
			if cell.grid == builds then drawBuild(cell, command) else drawOrder(cell, command) end
		end
	end
end

local function highlight(c, active)
	local x1, y1, x2, y2 = c.x1, c.y1, c.x2, c.y2
	glColor(1, 0.84, 0.54, active and 0.18 or 0.11)
	glRect(x1, y1, x2, y2)
	local line = max(1, round(scale))
	glColor(ui.accent)
	glRect(x1, y1, x2, y1 + line)
	glRect(x1, y2 - line, x2, y2)
	glRect(x1, y1, x1 + line, y2)
	glRect(x2 - line, y1, x2, y2)
	if active then glRect(x1 + 7*scale, y1, x2 - 7*scale, y1 + 2*line) end
end

-- Keep just the last two panels. Switching between a builder and an army
-- can then reuse both, even when their selections contain thousands of units.
local function matches(cache)
	return cache.orderPage == orders.page and cache.buildPage == builds.page
		and cache.multiMorph == orders.multiMorph and cache.icons == oldUnitpics
		and samePage(orders, cache.orders) and samePage(builds, cache.builds)
end

local function refreshDeck()
	if matches(deck) then return end
	deck, previous = previous, deck
	if matches(deck) then return end
	prepareTextures()
	-- Allocate once at the largest height that this layout can use.
	local h = ceil(min(388 * scale, screenH - (TOP + BOTTOM) * scale))
	ui.Cache(deck, drawDeck, 0, -h, width, h)
	deck.orderPage, deck.buildPage = orders.page, builds.page
	deck.multiMorph, deck.icons = orders.multiMorph, oldUnitpics
	deck.orders, deck.builds = orders.commands, builds.commands
end

function widget:DrawScreen()
	if height == 0 or Spring.IsGUIHidden() then return end
	if dirty then
		refreshDeck()
		dirty = false
	end
	gl.PushMatrix()
	gl.Translate(left, top, 0)
	ui.DrawCached(deck)
	local _, activeID = Spring.GetActiveCommand()
	local selected = byID[activeID]
	if selected then highlight(selected, true) end
	if hovered and hovered ~= selected then highlight(hovered, false) end
	gl.PopMatrix()
	glColor(1, 1, 1, 1)
end

function widget:IsAbove(x, y)
	return height > 0 and x >= left and x < left+width and y > top-height and y <= top
		and not Spring.IsGUIHidden() and not (WG.options and WG.options.isvisible())
end

local function hitTest(x, y)
	x, y = x-left, y-top
	for i = 1, #cells do
		local cell = cells[i]
		if x >= cell.x1 and x < cell.x2 and y >= cell.y1 and y < cell.y2 then return cell end
	end
end

local function tooltip(cell)
	if not cell then return idleText end
	if cell.pageDelta then return cell.pageDelta < 0 and "Previous page" or "Next page" end
	local command = cell.grid.commands[cell.index]
	local title = orderName[command.name]
	if title and command.tooltip and command.tooltip:sub(1, #command.name+1) == command.name .. ":" then
		return title .. command.tooltip:sub(#command.name+1)
	end
	return command.tooltip or title or command.name
end

function widget:GetTooltip(x, y)
	return tooltip(hitTest(x, y))
end

function widget:MousePress(x, y, button)
	if not self:IsAbove(x, y) then return false end
	if button == 2 then
		dragX, dragY = x-left, y-top
		return true
	end
	local cell = hitTest(x, y)
	if cell then
		if cell.pageDelta then
			changePage(cell.grid, cell.pageDelta)
		elseif button == 1 or button == 3 then
			local command = cell.grid.commands[cell.index]
			local index = Spring.GetCmdDescIndex(command.id)
			if index and not command.disabled then
				Spring.SetActiveCommand(index, button, button == 1, button == 3, Spring.GetModKeyState())
			end
		end
	end
	return true
end

function widget:MouseMove(x, y)
	if dragX then
		offsetX = (x - dragX) / scale
		offsetY = (screenH - y + dragY) / scale - TOP
		positionDeck()
	end
end

function widget:MouseRelease(x, y, button)
	if dragX and button == 2 then
		offsetX = left / scale
		offsetY = (screenH - top) / scale - TOP
		dragX, dragY = nil, nil
	end
	return -1
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	if not self:IsAbove(x, y) then return false end
	local cell = hitTest(x, y)
	if cell then changePage(cell.grid, up and -1 or 1) end
	return true
end

-- Let the engine assemble its real command descriptions, including orders
-- contributed by other widgets. Recoil needs one page to handle build hotkeys.
-- Slot zero with no command keeps it alive without allocating dummy pages.
local function layoutCommands(xIcons, yIcons, cmdCount, commands)
	widgetHandler.commands = commands
	widgetHandler.commands.n = cmdCount
	widgetHandler:CommandsChanged()
	return "", xIcons, yIcons, {}, widgetHandler.customCommands or {}, {}, {}, {}, {}, {}, {[0]=0}
end

function widget:CommandsChanged()
	pending = true
end

function widget:Initialize()
	WG.OtaIcons = oldUnitpics
	refreshScale()
	widgetHandler:ConfigLayoutHandler(layoutCommands)
	Spring.ForceLayoutUpdate()
end

function widget:FontsChanged()
	deck.orderPage, previous.orderPage = nil, nil
	dirty = true
end

function widget:ViewResize()
	-- Refresh text and opacity even if the screen size is unchanged.
	self:FontsChanged()
	refreshScale()
end

function widget:TextCommand(command)
	if command == "otaicons" then
		WG.OtaIcons = not WG.OtaIcons
		return true
	end
end

function widget:Update()
	if oldUnitpics ~= WG.OtaIcons then
		oldUnitpics = WG.OtaIcons
		dirty = true
	end
	if pending then
		local build, other
		if Spring.GetSelectedUnitsCount() > 0 then
			build, other = readCommands()
		else
			build, other = {}, {}
		end
		updatePage(orders, other)
		updatePage(builds, build)
		if dirty then layoutDeck() end
		pending = false
	end
	hovered, WG.hoverID = nil, nil
	if height == 0 or dragX then return end
	local x, y = Spring.GetMouseState()
	if self:IsAbove(x, y) then
		hovered = hitTest(x, y)
		if hovered and hovered.index then WG.hoverID = hovered.grid.commands[hovered.index].id end
		if WG.Red then WG.Red.SetTooltip(tooltip(hovered)) end
	end
end

function widget:GetConfigData()
	return {offsetX = offsetX, offsetY = offsetY, oldUnitpics = WG.OtaIcons}
end

function widget:SetConfigData(data)
	oldUnitpics = data.oldUnitpics == true
	if data.Config then
		-- Legacy Red stored separate rectangles at a reference height of 734.
		-- Follow the order panel when it was moved. The old default used OTA art.
		local pos = data.Config.ordermenu
		if pos and pos.px and pos.py then
			offsetX = pos.px * 576 / 734
			offsetY = (pos.py - 167) * 576 / 734
		end
	else
		offsetX, offsetY = data.offsetX or 0, data.offsetY or 0
	end
end

function widget:Shutdown()
	WG.hoverID = nil
	ui.Release(deck)
	ui.Release(previous)
	widgetHandler:ConfigLayoutHandler(true)
	Spring.ForceLayoutUpdate()
end
