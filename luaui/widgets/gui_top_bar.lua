function widget:GetInfo()
	return {
		name      = "Top Bar",
		desc      = "Shows resources, wind, commander counts and game menus.",
		author    = "Floris, Tech Annihilation contributors",
		license   = "GNU GPL, v2 or later",
		layer     = -99999,
		enabled   = true,
	}
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local comDefs = VFS.Include("LuaRules/Configs/comDefIDs.lua")
local receiveCount = tostring(Spring.GetModOptions().mo_enemycomcount) == "1"
local commanderIDs = {}
for id in pairs(comDefs) do commanderIDs[#commanderIDs + 1] = id end

local min, max, floor, abs = math.min, math.max, math.floor, math.abs
local format = string.format
local color, rect, text = gl.Color, gl.Rect, ui.Text
local texture, texRect = gl.Texture, gl.TexRect
local getMouse = Spring.GetMouseState
local width, height = gl.GetViewSizes()
local scale = ui.Scale(width, height)
local team, ally, spec
local frame, lastFrame = Spring.GetGameFrame(), -1
local readouts, menuCache = {}, {}
local blades
local metal = {key = "metal", name = "Metal", tint = {0.86, 0.91, 0.94, 1}}
local energy = {key = "energy", name = "Energy", tint = {1, 0.89, 0.31, 1}}
local wind, commanders, menu, rejoin, quitBox, buttons
local windSpeed, windAngle = 0, 0
local allies, enemies, countDirty = 0, "?", true
local drag, tooltipTarget, quitOpen, pinsDirty
local quitPosition = ui.WindowDrag()
local shader, checkTimer = nil, 1
local serverFrame, startTime, stampTotal, stampCount = 0, nil, 0, 0
local haveProgress, catchingUp = false, false
local menuItems = {
	{"matchResults", "Results"}, {"teamstats", "Stats"}, {"commands", "Cmd"}, {"keybinds", "Keys"},
	{"changelog", "Changes"}, {"options", "Options"}, {"quit", "Quit"},
}

local function contains(box, x, y)
	return x >= box[1] and x < box[3] and y >= box[2] and y <= box[4]
end

local function isMenuAt(x, y)
	return contains(menu, x, y)
end

local function short(n)
	if n >= 10000000 then return format("%.0fm", n / 1000000) end
	if n >= 10000 then return format("%.0fk", n / 1000) end
	return tostring(n)
end

local function label(value, x, y, size, limit, align, tint)
	local w = ui.Width(value, size)
	if w > limit then size = size * limit / w end
	text(value, x, y, size, align, tint)
end

local function panel(box)
	ui.Panel(box[1], box[2], box[3], box[4])
end

local function icon(path, x, y, w, h)
	texture(path)
	texRect(x - w/2, y - h/2, x + w/2, y + h/2)
	texture(false)
end

local function setupResource(r, x)
	local s = scale
	r.box = {x, height - 31*s, x + 181*s, height}
	r.left, r.right = x + 27*s, x + 174*s
	r.width = r.right - r.left
	r.bottom, r.top = height - 26*s, height - 22*s
	r.share = {tip = r.name .. " sharing threshold\nDrag to set when excess goes to allies."}
	r.tips = {
		{tip = r.name .. " income per second"},
		{tip = r.name .. " demand per second"},
		{tip = "Stored " .. r.key .. "\nUse the player list or H to share with a player."},
		{tip = r.name .. " storage capacity"},
	}
	if r == energy then
		r.convert = {tip = "Energy conversion threshold\nDrag to set how much energy converters reserve."}
	end
end

local function drawResource(r)
	panel(r.box)
	color(1, 1, 1, 1)
	local size = (r == metal and 27 or 23)*scale
	icon(LUAUI_DIRNAME .. "Images/" .. r.key .. ".png", r.box[1] + 14*scale, height - 15.5*scale, size, size)
	color(0.03, 0.05, 0.06, 1)
	rect(r.left, r.bottom, r.right, r.top)
end

local function drawStock(r)
	local s = scale
	if r.fill > 0 then
		color(r.tint)
		rect(r.left, r.bottom, r.left + r.fill, r.top)
		color(1, 1, 1, 0.20)
		rect(r.left, r.top - s, r.left + r.fill, r.top)
	end
	label(r.stock, r.left + 91*s, height - 10.5*s, 13.5*s, 40*s, "cv", ui.text)
end

local function drawRates(r)
	local s, x, y = scale, r.left, height - 11*scale
	label(r.income, x, y, 11.5*s, 32*s, "v", ui.green)
	label(r.pull, x + 35*s, y, 11.5*s, 32*s, "v", ui.red)
	label(r.cap, r.right, y, 11*s, 31*s, "rv", ui.muted)
end

local function movePin(r, pin, fraction)
	local x = r.left + fraction * r.width
	if pin.x == x then return end
	pinsDirty = true
	pin.x = x
	-- Keep the thin handles draggable on very small HUDs.
	local half = max(4, 6*scale)
	local y = (r.top + r.bottom) / 2
	pin[1], pin[2] = x - half, y - half
	pin[3], pin[4] = x + half, y + half
end

-- Compare the visible labels and bar length. Above 10k, a stock change
-- often leaves both the abbreviated number and the last lit pixel intact.
local function readResource(r)
	local stock, cap, pull, income, _, share = Spring.GetTeamResources(team, r.key)
	stock, cap = stock or 0, cap or 0
	local fill = cap > 0 and floor(min(1, max(0, stock / cap)) * r.width + 0.5) or 0
	stock, cap = floor(stock + 0.5), floor(cap + 0.5)
	pull, income = floor((pull or 0) + 0.5), floor((income or 0) + 0.5)
	stock = stock >= 1000 and stock < 10000 and format("%d,%03d", floor(stock / 1000), stock % 1000) or short(stock)
	cap = cap >= 1000 and cap < 10000 and cap % 1000 == 0 and short(cap / 1000) .. "k" or short(cap)
	pull, income = pull > 0 and "-" .. short(pull) or "0", "+" .. short(income)
	if r.stock ~= stock or r.fill ~= fill or r.cap ~= cap or r.pull ~= pull or r.income ~= income then
		r.stock, r.fill, r.cap, r.pull, r.income = stock, fill, cap, pull, income
		readouts.dirty = true
	end
	if drag ~= r.share then movePin(r, r.share, share or 1) end
	if r.convert and drag ~= r.convert then
		local fraction = Spring.GetTeamRulesParam(team, "mmLevel")
		if fraction then
			movePin(r, r.convert, fraction)
		elseif r.convert.x then
			r.convert.x, pinsDirty = nil, true
		end
	end
end

local function drawPin(pin, expanded, tint, offset)
	local x, s = pin.x, scale
	local y = height - (24 + offset)*s
	local half = (expanded and 3.5 or 2)*s
	local h = (expanded and 5 or 3)*s
	color(0.025, 0.035, 0.04, 0.9)
	rect(x - half - 1, y - h - 1, x + half + 1, y + h + 1)
	color(tint)
	rect(x - half, y - h, x + half, y + h)
end

local function drawPins(r, expanded)
	-- Split coincident handles vertically so both remain reachable.
	local convert = r.convert
	local split = convert and convert.x and abs(convert.x - r.share.x) < 8*scale
	if convert and convert.x then drawPin(convert, expanded, ui.accent, split and -3 or 0) end
	drawPin(r.share, expanded, ui.red, split and 3 or 0)
end

local function pinAt(r, x, y)
	local a, b = r.share, r.convert
	if b and b.x and contains(b, x, y) then
		if not contains(a, x, y) then return b end
		if abs(a.x - b.x) < 8*scale then
			return y > height - 24*scale and b or a
		end
		return abs(x - b.x) < abs(x - a.x) and b or a
	end
	if contains(a, x, y) then return a end
end

local function resourceTip(r, x, y)
	local pin = pinAt(r, x, y)
	if pin then return pin end
	if y < r.top or x < r.left then return end
	local dx = (x - r.left) / scale
	return r.tips[dx < 34 and 1 or dx < 69 and 2 or dx < 113 and 3 or 4]
end

-- Count after commander lifecycle events have settled, once for the whole
-- batch. The enemy value for a player is only provided by the mod option.
local function countCommanders()
	local own, other = 0, 0
	for _, id in ipairs(Spring.GetAllyTeamList()) do
		if id == ally or spec then
			local count = 0
			for _, t in ipairs(Spring.GetTeamList(id)) do
				for def in pairs(comDefs) do
					count = count + (Spring.GetTeamUnitDefCount(t, def) or 0)
				end
			end
			if id == ally then own = count else other = other + count end
		end
	end
	allies = own
	if spec then enemies = other end
	countDirty = false
end

local function drawCommanders()
	local x, s = commanders[1] + 26*scale, scale
	label(tostring(allies), x, height - 9*s, 13*s, 17*s, "cv", ui.text)
	label(tostring(enemies), x, height - 22*s, 11*s, 17*s, "cv", ui.red)
end

local function drawWind()
	label(format("%.1f", windSpeed / 10), wind[1] + 25*scale, height - 9*scale, 13*scale, 23*scale, "cv", ui.text)
end

local function refresh()
	readResource(metal)
	readResource(energy)
	local oldAllies, oldEnemies = allies, enemies
	if countDirty then countCommanders() end
	if not spec then
		enemies = receiveCount and Spring.GetTeamRulesParam(team, "enemyComCount") or "?"
	end

	local _, _, _, speed = Spring.GetWind()
	local rounded = floor(speed * 10 + 0.5)
	if oldAllies ~= allies or oldEnemies ~= enemies or windSpeed ~= rounded then
		windSpeed = rounded
		readouts.dirty = true
	end
	if lastFrame >= 0 and frame > lastFrame then
		windAngle = (windAngle + (frame - lastFrame) * speed * 0.22) % 360
	end
	lastFrame = frame
end

local function menuChanged()
	local changed = false
	for _, item in ipairs(menuItems) do
		local api = WG[item[1]]
		local enabled = item[1] == "quit" or (api ~= nil and api.toggle ~= nil)
		if enabled ~= item.enabled then item.enabled, changed = enabled, true end
	end
	return changed
end

local function setupMenu()
	local s, sum, count = scale, 0, 0
	buttons = {}
	for _, item in ipairs(menuItems) do
		if item.enabled then
			sum = sum + ui.Width(item[2], 11*s)
			count = count + 1
		end
	end
	local w = min(220*s, sum + (14 * count + 6)*s)
	menu = {width - w, height - 31*s, width, height}
	-- Reclaim padding for the labels at the smallest scales.
	local compact = s < 0.9
	local available = w - ((compact and 4 or 7)*count + 6)*s
	local fontSize = min((compact and 13 or 11)*s, 11*s * available / sum)
	menu.baseline = ui.TextBaseline((menu[2] + menu[4]) / 2, fontSize)
	local pad = (w - 6*s - sum * fontSize / (11*s)) / count
	local x = menu[1] + 3*s
	for _, item in ipairs(menuItems) do
		if item.enabled then
			local stop = x + ui.Width(item[2], fontSize) + pad
			buttons[#buttons + 1] = {x, menu[2], stop, height,
				key = item[1], title = item[2], size = fontSize}
			x = stop
		end
	end
end

local function drawReadouts()
	local s = scale
	drawResource(metal)
	drawResource(energy)
	panel(wind)
	panel(commanders)
	color(ui.muted)
	icon(LUAUI_DIRNAME .. "Images/pole.png", wind[1] + 8*s, height - 18*s, 3*s, 10*s)
	color(ui.green)
	icon(LUAUI_DIRNAME .. "Images/comicon.png", commanders[1] + 10*s, height - 15.5*s, 12*s, 14*s)
	ui.BeginText()
	label("Wind", wind[1] + 25*s, height - 22*s, 9.5*s, 22*s, "cv", ui.muted)
	drawStock(metal)
	drawRates(metal)
	drawStock(energy)
	drawRates(energy)
	drawCommanders()
	drawWind()
	ui.EndText()
	if readouts.pins then
		drawPins(metal, false)
		drawPins(energy, false)
	end
end

local function drawMenu()
	panel(menu)
	ui.BeginText()
	for _, b in ipairs(buttons) do
		text(b.title, (b[1] + b[3])/2, menu.baseline, b.size, "cx", b.key == "options" and ui.accent or ui.text)
	end
	ui.EndText()
end

local function drawBlades()
	local s = scale
	color(ui.muted)
	texture(":c:" .. LUAUI_DIRNAME .. "Images/blades.png")
	texRect(-3.5*s, -4.55*s, 5.95*s, 5.25*s)
	texture(false)
end

local function blur(key, box)
	if not shader then return end
	if box then
		shader.InsertRect(box[1], box[2], box[3], box[4], "topbar_" .. key)
	else
		shader.RemoveRect("topbar_" .. key)
	end
end

local function layout()
	local s = scale
	local x = floor(width/2 - 222*s + 0.5)
	setupResource(metal, x)
	setupResource(energy, x + 183*s)
	wind = {x + 366*s, height - 31*s, x + 404*s, height,
		tip = "Wind speed\nMinimum " .. Game.windMin .. "   Maximum " .. Game.windMax}
	commanders = {x + 406*s, height - 31*s, x + 444*s, height,
		tip = "Allied and enemy commanders\nClick to select your commanders."}
	rejoin = {x - 110*s, height - 31*s, x - 3*s, height, tip = "Catching up to the server"}
	menuChanged()
	setupMenu()
	local cx, cy = width/2, height/2
	quitBox = {cx - 160*s, cy - 54*s, cx + 160*s, cy + 54*s,
		cancel = {cx - 148*s, cy - 40*s, cx - 56*s, cy - 6*s},
		resign = {cx - 46*s, cy - 40*s, cx + 46*s, cy - 6*s},
		quit = {cx + 56*s, cy - 40*s, cx + 148*s, cy - 6*s}}
	quitPosition:SetBounds(width, height, quitBox[1], quitBox[2], quitBox[3], quitBox[4])
	drag = nil
	readouts.dirty, menuCache.dirty = true, true
	if blades then gl.DeleteList(blades) end
	blades = gl.CreateList(drawBlades)
	refresh()
	shader = WG.guishader_api
	blur("metal", metal.box)
	blur("energy", energy.box)
	blur("coms", commanders)
	blur("wind", wind)
	blur("buttons", menu)
	blur("rejoin", catchingUp and rejoin)
	blur("screenblur", quitOpen and {0, 0, width, height})
end

local function setQuit(open)
	quitOpen = open
	quitPosition:Stop()
	blur("screenblur", open and {0, 0, width, height})
end

local function quitButton(box, title, tint, x, y)
	ui.Button(box[1], box[2], box[3], box[4], false, contains(box, x, y))
	text(title, (box[1]+box[3])/2, (box[2]+box[4])/2, 14*scale, "cv", tint)
end

local function drawQuit(x, y)
	color(0.01, 0.02, 0.035, 0.45)
	rect(0, 0, width, height)
	gl.PushMatrix()
	gl.Translate(quitPosition.x, quitPosition.y, 0)
	x, y = x-quitPosition.x, y-quitPosition.y
	panel(quitBox)
	text(spec and "Leave this match?" or "Resign or quit to desktop?", width/2, height/2 + 23*scale, 16*scale, "cv", ui.text)
	quitButton(quitBox.cancel, "Cancel", ui.text, x, y)
	if not spec then quitButton(quitBox.resign, "Resign", ui.accent, x, y) end
	quitButton(quitBox.quit, "Quit", ui.red, x, y)
	gl.PopMatrix()
end

local function applyMenu(key)
	local api = WG[key]
	if WG.gameinfo then WG.gameinfo.toggle(false) end
	for _, b in ipairs(buttons) do
		local item = WG[b.key]
		if item and b.key ~= key then item.toggle(false) end
	end
	if key == "quit" then
		setQuit(true)
	elseif api then
		api.toggle()
	end
end

local function setProgress(server, threshold)
	serverFrame = server
	local visible = server - frame >= threshold
	if visible ~= catchingUp then
		catchingUp = visible
		blur("rejoin", visible and rejoin)
	end
end

function widget:GameProgress(server)
	haveProgress = true
	setProgress(server, 120)
end

-- Fall back to the original clients' cached start timestamps until the
-- server sends a GameProgress event. Ignore malformed or stale messages.
function widget:RecvLuaMsg(msg, playerID)
	if haveProgress or not startTime or frame > 150 or Spring.IsReplay() then return end
	if not spec and playerID ~= Spring.GetMyPlayerID() then return end
	local stamp = tonumber(msg:match("^rejnProg (%d+)$"))
	if not stamp or stamp >= 86400 then return end
	local elapsed = (startTime - stamp + 43200) % 86400 - 43200
	stampTotal, stampCount = stampTotal + elapsed, stampCount + 1
	setProgress(30 * stampTotal / stampCount, 1800)
end

local function drawRejoin()
	panel(rejoin)
	local s, x = scale, rejoin[1] + 6*scale
	text("Catching up", (rejoin[1] + rejoin[3])/2, height - 11*s, 12*s, "cv", ui.text)
	color(0.04, 0.06, 0.075, 1)
	rect(x, height - 26*s, x + 95*s, height - 22*s)
	color(ui.green)
	rect(x, height - 26*s, x + 95*s * min(1, frame / serverFrame), height - 22*s)
end

local function setTeam()
	spec = Spring.GetSpectatingState()
	team, ally = Spring.GetMyTeamID(), Spring.GetMyAllyTeamID()
	countDirty, lastFrame, drag = true, -1, nil
end

function widget:PlayerChanged()
	setTeam()
end

function widget:TeamChanged()
	countDirty = true
end

local function commanderChanged(self, unitID, defID)
	if comDefs[defID] then countDirty = true end
end
widget.UnitCreated = commanderChanged
widget.UnitDestroyed = commanderChanged
widget.UnitGiven = commanderChanged
widget.UnitTaken = commanderChanged

function widget:GameFrame(n)
	frame = n
	if not startTime and n > 0 then
		setTeam()
		local now = os.date("!*t")
		startTime = now.hour*3600 + now.min*60 + now.sec
		if not Spring.IsReplay() then Spring.SendLuaUIMsg("rejnProg " .. startTime) end
	end
end

function widget:Update(dt)
	if spec and team ~= Spring.GetMyTeamID() then setTeam() end
	if frame ~= lastFrame or countDirty then refresh() end
	if catchingUp then
		serverFrame = serverFrame + dt * 30
		if serverFrame - frame < 20 then setProgress(serverFrame, 120) end
	end
	-- Menu providers register after the top bar and may be toggled in-game.
	checkTimer = checkTimer + dt
	if checkTimer >= 0.5 then
		checkTimer = 0
		if menuChanged() or shader ~= WG.guishader_api then layout() end
	end
end

local function setTooltip(target, box)
	if target == tooltipTarget then return end
	tooltipTarget = target
	if WG.tooltip then
		if target then
			WG.tooltip.AddTooltip("classic_topbar", box or target, target.tip)
		else
			WG.tooltip.RemoveTooltip("classic_topbar")
		end
	end
end

local function buttonAt(x, y)
	for _, b in ipairs(buttons) do
		if contains(b, x, y) then return b end
	end
end

function widget:DrawScreen()
	if Spring.IsGUIHidden() then return end
	local x, y, down = getMouse()
	local overMetal = contains(metal.box, x, y)
	local overEnergy = contains(energy.box, x, y)
	-- Keep the menu independent of changing resource values. While a slider
	-- is active, draw its pins live so dragging never repaints the strip.
	local resting = spec or not (overMetal or overEnergy or drag)
	if readouts.dirty or readouts.pins ~= resting or (resting and pinsDirty) then
		readouts.pins = resting
		local left, bottom = metal.box[1], floor(metal.box[2]) - 1
		ui.Cache(readouts, drawReadouts, left, bottom, math.ceil(commanders[3]) - left, height - bottom)
		readouts.dirty, pinsDirty = false, false
	end
	if menuCache.dirty then
		local left, bottom = floor(menu[1]), floor(menu[2])
		ui.Cache(menuCache, drawMenu, left, bottom, width - left, height - bottom)
		menuCache.dirty = false
	end
	ui.DrawCached(readouts)
	ui.DrawCached(menuCache)
	gl.PushMatrix()
	gl.Translate(wind[1] + 8*scale, height - 13*scale, 0)
	gl.Rotate(windAngle, 0, 0, 1)
	gl.CallList(blades)
	gl.PopMatrix()
	if not resting then
		drawPins(metal, overMetal or drag == metal.share)
		drawPins(energy, overEnergy or drag == energy.share or drag == energy.convert)
	end
	if catchingUp then drawRejoin() end

	-- Only register the active tooltip. The tooltip widget tests every
	-- registered area on every draw, even when the mouse is on the map.
	local target, box
	if quitOpen then
		drawQuit(x, y)
	elseif isMenuAt(x, y) then
		local b = buttonAt(x, y)
		if b then
			color(1, 1, 1, down and 0.21 or 0.12)
			rect(b[1], b[2], b[3], b[4])
			color(b.key == "quit" and ui.red or ui.accent)
			rect(b[1], b[2], b[3], b[2] + 1.5*scale)
		end
	elseif not drag and y >= menu[2] then
		if overMetal then
			target, box = resourceTip(metal, x, y), metal.box
		elseif overEnergy then
			target, box = resourceTip(energy, x, y), energy.box
		elseif contains(commanders, x, y) then
			target = commanders
		elseif contains(wind, x, y) then
			target = wind
		elseif catchingUp and contains(rejoin, x, y) then
			target = rejoin
		end
	end
	setTooltip(target, box)
	color(1, 1, 1, 1)
end

function widget:IsAbove(x, y)
	if Spring.IsGUIHidden() then return false end
	if quitOpen then return true end
	if y < menu[2] then return false end
	return isMenuAt(x, y) or contains(metal.box, x, y) or contains(energy.box, x, y)
		or contains(wind, x, y) or contains(commanders, x, y) or (catchingUp and contains(rejoin, x, y))
end

function widget:KeyPress(key)
	if quitOpen and key == 27 then
		setQuit(false)
		return true
	end
end

function widget:MousePress(x, y, button)
	if not self:IsAbove(x, y) then return false end
	if quitOpen and button == 2 then quitPosition:Start(x, y) end
	if button ~= 1 or quitPosition.grabX then return true end
	if quitOpen then
		x, y = x-quitPosition.x, y-quitPosition.y
		if contains(quitBox.quit, x, y) then
			setQuit(false)
			Spring.SendCommands("QuitForce")
		elseif not spec and contains(quitBox.resign, x, y) then
			setQuit(false)
			Spring.SendCommands("spectator")
		elseif contains(quitBox.cancel, x, y) then
			setQuit(false)
		end
	elseif isMenuAt(x, y) then
		local b = buttonAt(x, y)
		if b then applyMenu(b.key) end
	elseif contains(commanders, x, y) then
		local units = Spring.GetTeamUnitsByDefs(team, commanderIDs)
		if units and #units > 0 then Spring.SelectUnitArray(units) end
	elseif contains(wind, x, y) and WG.teamstats then
		applyMenu("teamstats")
	elseif not spec then
		drag = pinAt(metal, x, y) or pinAt(energy, x, y)
		if drag then drag.sent = nil end
	end
	return true
end

local function adjustSlider(x)
	if not drag or spec then return end
	local r = drag == metal.share and metal or energy
	local fraction = min(1, max(0, (x - r.left) / r.width))
	if drag == energy.convert then
		-- Match the existing converter reserve range and LuaRules protocol.
		local percent = min(88, max(12, floor(100*fraction + 0.5)))
		fraction = percent / 100
		if drag.sent ~= fraction then Spring.SendLuaRulesMsg(string.char(137) .. percent) end
	elseif drag.sent ~= fraction then
		Spring.SetShareLevel(r.key, fraction)
	end
	drag.sent = fraction
	movePin(r, drag, fraction)
end

function widget:MouseMove(x, y)
	if quitOpen then quitPosition:Move(x, y) else adjustSlider(x) end
end

function widget:MouseRelease(x, y, button)
	if button == 2 then quitPosition:Stop() end
	if button == 1 and drag then
		adjustSlider(x)
		drag = nil
	end
	return -1
end

function widget:ViewResize()
	width, height = gl.GetViewSizes()
	scale = ui.Scale(width, height)
	layout()
end

function widget:FontsChanged()
	layout()
end

function widget:Initialize()
	WG.energyConversion = WG.energyConversion or {convertCapacities = VFS.Include("LuaRules/Configs/maker_defs.lua")}
	Spring.SendCommands("resbar 0")
	-- Resolve named textures before recording the display list fallback.
	for _, file in ipairs({"metal", "energy", "pole", "comicon"}) do
		gl.TextureInfo(LUAUI_DIRNAME .. "Images/" .. file .. ".png")
	end
	gl.TextureInfo(":c:" .. LUAUI_DIRNAME .. "Images/blades.png")
	setTeam()
	layout()
	WG.topbar = {
		IsMenuAt = isMenuAt,
		GetPosition = function()
			return {metal.box[1], menu[2], width, height, scale, menu[2]}
		end,
	}
end

function widget:Shutdown()
	Spring.SendCommands("resbar 1")
	WG.topbar = nil
	setTooltip(nil)
	ui.Release(readouts)
	ui.Release(menuCache)
	if blades then gl.DeleteList(blades) end
	for _, key in ipairs({"metal", "energy", "wind", "coms", "buttons", "rejoin", "screenblur"}) do
		blur(key, nil)
	end
end
