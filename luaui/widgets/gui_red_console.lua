-- disable as clipLine is very slow on headless
local isHeadless = Platform.isHeadless
if isHeadless == nil then
    -- Recoil 2025.06.05 exposes the build type through Engine.buildFlags.
    isHeadless = Engine.buildFlags:find("Headless", 1, true) or Spring.GetConfigInt("Headless", 0) ~= 0
end
if isHeadless then return false end

function widget:GetInfo()
	return {
		name = "Red Console2", --version 4.1
		desc = "Requires Red UI Framework",
		author = "Regret",
		date = "29 may 2015",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = true, --enabled by default
		handler = true, --can use widgetHandler:x()

	}
end

local vsx, vsy = gl.GetViewSizes()
local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local widgetScale = ui.Scale(vsx, vsy)
local NeededFrameworkVersion = 8
local SoundIncomingChat = "sounds/beep4.wav"
local SoundIncomingChatVolume = 1.0
local gameOver = false
local lastConnectionAttempt = ""
--todo: dont cut words apart when clipping text 
local cbackground, cborder, cbuttonbackground = include("Configs/ui_config.lua")
local console, elapsed, cache = nil, 0, {}
local slen = string.len
local ssub = string.sub
local sgsub = string.gsub
local sfind = string.find
local sformat = string.format
local schar = string.char
local sgsub = string.gsub
local mfloor = math.floor
local sbyte = string.byte
local sreverse = string.reverse
local mmax = math.max
local glGetTextWidth = gl.GetTextWidth
local sGetPlayerRoster = Spring.GetPlayerRoster
local sGetTeamColor = Spring.GetTeamColor
local sGetMyAllyTeamID = Spring.GetMyAllyTeamID
local sGetModKeyState = Spring.GetModKeyState
local spPlaySoundFile = Spring.PlaySoundFile
local sGetMyPlayerID = Spring.GetMyPlayerID

local Config = {
	console = {
		px = vsx * 0.5 - 222 * widgetScale,
		py = 31 * widgetScale + 2,
		sx = 444 * widgetScale,
		fontsize = 11.5 * widgetScale * 0.8,
		minlines = 1, --minimal number of lines to display
		maxlines = 6,
		maxlinesScrollmode = 8,
		maxage = 15, --max time for a message to be displayed, in seconds
		margin = 7 * widgetScale, --distance from background border
		fadetime = 0.25, --fade effect time, in seconds
		fadedistance = 100 * widgetScale, --distance from cursor at which console shows up when empty
		filterduplicates = true, --group identical lines, f.e. ( 5x Nickname: blahblah)
		--note: transparency for text not supported yet
		cothertext = {1, 1, 1, 1}, --normal chat color
		callytext = {0, 1, 0, 1}, --ally chat
		cspectext = {1, 1, 0, 1}, --spectator chat
		cotherallytext = {1, 0.5, 0.5, 1}, --enemy ally messages (seen only when spectating)
		cmisctext = {0.78, 0.78, 0.78, 1}, --everything else
		cgametext = {0.4, 1, 1, 1}, --server (autohost) chat
		cbackground = {0.055, 0.071, 0.082, 0.72},
		cborder = cborder,
		dragbutton = {2}, --middle mouse button
		tooltip = {
			background = "In CTRL+F11 mode:  Hold \255\255\255\1middle mouse button\255\255\255\255 to drag the console.\n" .. "- Press \255\255\255\1CTRL\255\255\255\255 while mouse is above the \nconsole to activate chatlog viewing.\n" .. "- Use mousewheel (+hold \255\255\255\1SHIFT\255\255\255\255 for speedup)\n to scroll through the chatlog.",
		},
	},
}

local function IncludeRedUIFrameworkFunctions()
	New = WG.Red.New(widget)
	Copy = WG.Red.Copytable
	SetTooltip = WG.Red.SetTooltip
	GetSetTooltip = WG.Red.GetSetTooltip
	Screen = WG.Red.Screen
	GetWidgetObjects = WG.Red.GetWidgetObjects
end

local function RedUIchecks()
	local color = "\255\255\255\1"
	local passed = true

	if type(WG.Red) ~= "table" then
		Spring.Echo(color .. widget:GetInfo().name .. " requires Red UI Framework.")
		passed = false
	elseif type(WG.Red.Screen) ~= "table" then
		Spring.Echo(color .. widget:GetInfo().name .. ">> strange error.")
		passed = false
	elseif WG.Red.Version < NeededFrameworkVersion then
		Spring.Echo(color .. widget:GetInfo().name .. ">> update your Red UI Framework.")
		passed = false
	end

	if not passed then
		widgetHandler:ToggleWidget(widget:GetInfo().name)

		return false
	end

	IncludeRedUIFrameworkFunctions()

	return true
end

--autoresize v2
-- Reposition the console only on a real resize or a HUD size change.
function widget:ViewResize(w, h)
	if not console then return end
	local previous = widgetScale
	widgetScale = ui.Scale(w, h)
	local ratio = widgetScale / previous
	for _, obj in ipairs(GetWidgetObjects(widget)) do
		obj.px = w * 0.5 + (obj.px - vsx * 0.5) * ratio
		obj.py = 2 + (obj.py - 2) * ratio
		if obj.sx then obj.sx = obj.sx * ratio end
		if obj.sy then obj.sy = obj.sy * ratio end
		if obj.fontsize then obj.fontsize = obj.fontsize * ratio end
	end
	console.lines.fontsize = console.lines.fontsize * ratio
	console.lines.margin = console.lines.margin * ratio
	cache.dirty = true
	vsx, vsy = w, h
end

local function createconsole(r)
	local vars = {consolehistory = {}}

	local lines = {fontsize = r.fontsize, margin = r.margin, caption = ""}

	local activationarea = {
		"area", px = r.px - r.fadedistance,
		py = r.py - r.fadedistance,
		sx = r.sx + r.fadedistance * 2,
		sy = 0,
		mousewheel = function(up, mx, my, self)
			if vars.browsinghistory then
				local alt, ctrl, meta, shift = Spring.GetModKeyState()
				local step = 1

				if shift then
					step = 5
				end

				if vars.historyoffset == nil then
					vars.historyoffset = 0
				end

				if up then
					vars.historyoffset = vars.historyoffset + step
					vars._forceupdate = true
				else
					vars.historyoffset = vars.historyoffset - step
					vars._forceupdate = true
				end

				vars.historyoffset = math.max(0, math.min(vars.historyoffset, #vars.consolehistory - r.maxlinesScrollmode))
			end
		end,
	}

	-- Red handles pointer events and fading. The console paints its text,
	-- duplicate counters and background together in one cached panel.
	local background = {
		"rectangle", draw = false, px = r.px,
		py = r.py,
		sx = r.sx,
		sy = r.maxlines * r.fontsize + r.margin * 2,
		color = r.cbackground,
		border = r.cborder,
		movable = r.dragbutton,
		obeyscreenedge = true,
		overrideclick = {2},
		movableslaves = {activationarea},
		effects = {
			fadein_at_activation = r.fadetime,
			fadeout_at_deactivation = r.fadetime,
		},
	}

	activationarea.onupdate = function(self)
		local fadedistance = (self.sx - background.sx) / 2
		self.sy = background.sy + fadedistance * 2
		self.px = background.px - fadedistance
		self.py = background.py - fadedistance

		if not self._mousenotover then
			background.active = nil --activate

			if vars._empty then
				background.sy = r.minlines * lines.fontsize + lines.margin * 2
			end

			local alt, ctrl, meta, shift = Spring.GetModKeyState()

			if ctrl and not vars.browsinghistory then
				if vars._skipagecheck == nil then
					vars._forceupdate = true
					vars.nextupdate = -1
					vars.browsinghistory = true
					vars.historyoffset = 0
					self.overridewheel = true
				end

				vars._skipagecheck = true
				vars._usecounters = false
			end
		else
			if vars._skipagecheck ~= nil then
				vars._forceupdate = true
				vars.browsinghistory = nil
				vars.historyoffset = 0
				self.overridewheel = nil
				vars._skipagecheck = nil
				vars._usecounters = nil
			end
		end

		self._mousenotover = nil
	end

	activationarea.mousenotover = function(mx, my, self)
		self._mousenotover = true

		if vars._empty then
			background.active = false
		end
	end

	New(activationarea)
	New(background)
	--tooltip
	background.mouseover = function(mx, my, self)
		SetTooltip(r.tooltip.background)
	end

	background.active = nil

	return {
		["background"] = background,
		["lines"] = lines,
		["counters"] = {},
		["vars"] = vars
	}
end

-- search prevline and find the final instance of a colour code
local function lineColour(prevline)
	local prevlineReverse = sreverse(prevline)
	local newlinecolour = ""
	local colourCodePosReverse = sfind(prevlineReverse, "\255") --search string from back to front

	if colourCodePosReverse then
		for i = 0, 2 do
			if ssub(prevlineReverse, colourCodePosReverse + 3 - i, colourCodePosReverse + 3 - i) == "\255" then
				colourCodePosReverse = colourCodePosReverse + 3 - i
				break
			end
		end

		local colourCodePos = slen(prevline) - colourCodePosReverse + 1

		if slen(ssub(prevline, colourCodePos)) >= 4 then
			newlinecolour = ssub(prevline, colourCodePos, colourCodePos + 3)
		end
	end

	return newlinecolour
end

local function clipLine(line, fontsize, maxwidth)
	-- Avoid measuring every prefix of a message that already fits.
	if glGetTextWidth(line) * fontsize <= maxwidth then return {line}, #line end
	local clipped = {}
	local firstclip = line:len()
	local firstpass = true

	--loops over lines
	while 1 do
		local linelen = slen(line)
		local i = 1

		-- loop through potential positions where we might need to clip
		while 1 do
			if glGetTextWidth(ssub(line, 1, i + 1)) * fontsize > maxwidth then
				local test = line
				local newlinecolour = ""

				-- set colour of new clipped line
				if firstpass == nil then
					newlinecolour = lineColour(clipped[#clipped])
				end

				local newline = newlinecolour .. ssub(test, 1, i)
				clipped[#clipped + 1] = newline
				line = ssub(line, i + 1)

				if firstpass then
					firstclip = i
					firstpass = nil
				end

				break
			end

			i = i + 1
			if i > linelen then break end
		end

		-- check if we need to clip again
		local width = glGetTextWidth(line) * fontsize
		if width <= maxwidth then break end
	end

	-- put remainder of line into final clipped line
	local newlinecolour = ""

	if #clipped > 0 then
		newlinecolour = lineColour(clipped[#clipped])
	end

	clipped[#clipped + 1] = newlinecolour .. line

	return clipped, firstclip
end

local function clipHistory(g, oneline)
	local history = g.vars.consolehistory
	local maxsize = g.background.sx - g.lines.margin
	local fontsize = g.lines.fontsize

	if oneline then
		local line = history[#history]
		if line == nil or line[1] == nil then return end
		local lines, firstclip = clipLine(line[1], fontsize, maxsize)
		line[1] = ssub(line[1], 1, firstclip)

		for i = 1, #lines do
			if i > 1 then
				history[#history + 1] = {line[4] .. lines[i], line[2], line[3], line[4], line[5]}
			end
		end
	else
		local clippedhistory = {}

		for i = 1, #history do
			local line = history[i]
			local lines, firstclip = clipLine(line[1], fontsize, maxsize)
			lines[1] = ssub(line[1], 1, firstclip)

			for i = 1, #lines do
				if i > 1 then
					clippedhistory[#clippedhistory + 1] = {line[4] .. lines[i], line[2], line[3], line[4], line[5]}
				else
					clippedhistory[#clippedhistory + 1] = {lines[i], line[2], line[3], line[4], line[5]}
				end
			end
		end

		g.vars.consolehistory = clippedhistory
	end
end

local function convertColor(r, g, b)
	return schar(255, r * 255, g * 255, b * 255)
end

local function processLine(line, g, cfg, newlinecolor)
	if g.vars.browsinghistory then
		if g.vars.historyoffset == nil then
			g.vars.historyoffset = 0
		end

		g.vars.historyoffset = g.vars.historyoffset + 1
	end

	g.vars.nextupdate = 0
	local roster = sGetPlayerRoster()
	--[[DEBUG
	for i,el in pairs(roster) do
		if i==1 then
			Spring.Echo(#el)
			for j,val in pairs(el) do
				Spring.Echo(j,val)
			end
		end
		Spring.Echo(i,el)
	end
	--]]
	local names = {}

	for i = 1, #roster do
		names[roster[i][1]] = {roster[i][4], roster[i][5], roster[i][3], roster[i][2]}
	end

	local name = ""
	local text = ""
	local linetype = 0 --other
	local ignoreThisMessage = false

	if not newlinecolor then
		if names[ssub(line, 2, (sfind(line, "> ") or 1) - 1)] ~= nil then
			linetype = 1 --playermessage
			name = ssub(line, 2, sfind(line, "> ") - 1)
			text = ssub(line, slen(name) + 4)
		elseif names[ssub(line, 2, (sfind(line, "] ") or 1) - 1)] ~= nil then
			linetype = 2 --spectatormessage
			name = ssub(line, 2, sfind(line, "] ") - 1)
			text = ssub(line, slen(name) + 4)
		elseif names[ssub(line, 2, (sfind(line, "(replay)") or 3) - 3)] ~= nil then
			linetype = 2 --spectatormessage
			name = ssub(line, 2, sfind(line, "(replay)") - 3)
			text = ssub(line, slen(name) + 13)
		elseif names[ssub(line, 1, (sfind(line, " added point: ") or 1) - 1)] ~= nil then
			linetype = 3 --playerpoint
			name = ssub(line, 1, sfind(line, " added point: ") - 1)
			text = ssub(line, slen(name .. " added point: ") + 1)
		elseif ssub(line, 1, 1) == ">" then
			linetype = 4 --gamemessage
			text = ssub(line, 3)

			--player speaking in battleroom
			if ssub(line, 1, 3) == "> <" then
				local i = sfind(ssub(line, 4, slen(line)), ">")

				if i then
					name = ssub(line, 4, i + 2)
				else
					name = "unknown"
				end
			end
		end
	end

	-- -- filter Sync error
	-- if sfind(line, "Error: %[DESYNC WARNING%] ") then
	-- 		ignoreThisMessage = true
	-- end

	-- filter Connection attempts
	if sfind(line, "Connection attempt from ") then
		name = ssub(line, 25)
		lastConnectionAttempt = name
		ignoreThisMessage = true
	end

	-- filter Connection established
	if sfind(line, "Connection established") then
		name = lastConnectionAttempt
		ignoreThisMessage = true
	end

	if sfind(line, "~") or sfind(line, "::") then
		ignoreThisMessage = true
	end
	if sfind(line, "server=") or sfind(line, "client=") or sfind(line, "GameID:") then
		ignoreThisMessage = true
	end


	if linetype == 0 then
		--filter out some engine messages; 
		--2 lines (instead of 4) appears when player connects
		if sfind(line, "-> Version") or sfind(line, "ClientReadNet") or sfind(line, "Address") then
			ignoreThisMessage = true
		end

		if sfind(line, "Wrong network version") then
			local n, _ = sfind(line, "Message")

			if n ~= nil then
				line = ssub(line, 1, n - 3) --shorten so as these messages don"t get clipped and can be detected as duplicates
			end
		end

		if gameOver then
			if sfind(line, "left the game") then
				ignoreThisMessage = true
			end
		end
	end

	--ignore messages from muted--
	if WG.ignoredPlayers and WG.ignoredPlayers[name] then
		ignoreThisMessage = true
		--Spring.Echo ("blocked message by " .. name)
	end

	local MyAllyTeamID = sGetMyAllyTeamID()
	local textcolor = nil
	local playSound = false

	--playermessage
	if linetype == 1 then
		local c = cfg.cothertext
		local misccolor = convertColor(c[1], c[2], c[3])

		if sfind(text, "Allies: ") == 1 then
			text = ssub(text, 9)

			if names[name][1] == MyAllyTeamID then
				c = cfg.callytext
			else
				c = cfg.cotherallytext
			end
		elseif sfind(text, "Spectators: ") == 1 then
			text = ssub(text, 13)
			c = cfg.cspectext
		end

		textcolor = convertColor(c[1], c[2], c[3])
		local r, g, b, a = sGetTeamColor(names[name][3])
		local namecolor = convertColor(r, g, b)
		line = namecolor .. name .. misccolor .. ": " .. textcolor .. text
		playSound = true
	elseif linetype == 2 then
		--spectatormessage
		local c = cfg.cothertext
		local misccolor = convertColor(c[1], c[2], c[3])

		if sfind(text, "Allies: ") == 1 then
			text = ssub(text, 9)
			c = cfg.cspectext
		elseif sfind(text, "Spectators: ") == 1 then
			text = ssub(text, 13)
			c = cfg.cspectext
		end

		textcolor = convertColor(c[1], c[2], c[3])
		c = cfg.cspectext
		local namecolor = convertColor(c[1], c[2], c[3])
		line = namecolor .. "(s) " .. name .. misccolor .. ": " .. textcolor .. text
		playSound = true
	elseif linetype == 3 then
		--playerpoint
		local c = cfg.cspectext
		local namecolor = convertColor(c[1], c[2], c[3])
		local spectator = true

		if names[name] ~= nil then
			spectator = names[name][2]
		end

		if spectator then
			name = "(s) " .. name
		else
			local r, g, b, a = sGetTeamColor(names[name][3])
			namecolor = convertColor(r, g, b)
		end

		c = cfg.cotherallytext

		if spectator then
			c = cfg.cspectext
		elseif names[name][1] == MyAllyTeamID then
			c = cfg.callytext
		end

		textcolor = convertColor(c[1], c[2], c[3])
		c = cfg.cothertext
		local misccolor = convertColor(c[1], c[2], c[3])
		line = namecolor .. name .. misccolor .. " * " .. textcolor .. text
	elseif linetype == 4 then
		--gamemessage
		local c = cfg.cgametext
		textcolor = convertColor(c[1], c[2], c[3])
		line = textcolor .. "> " .. text
	else --every other message
		local c = cfg.cmisctext
		textcolor = convertColor(c[1], c[2], c[3])
		line = textcolor .. line
	end

	local history = g.vars.consolehistory

	--mute--
	if not ignoreThisMessage then
		local lineID = #history + 1

		history[#history + 1] = {line, elapsed, lineID, textcolor, linetype}

		if playSound then
			spPlaySoundFile(SoundIncomingChat, SoundIncomingChatVolume, nil, "ui")
		end
	end

	return history[#history]
end

local function updateconsole(g, cfg)
	local forceupdate = g.vars._forceupdate
	local justforcedupdate = g.vars._justforcedupdate

	if forceupdate and (not justforcedupdate) then
		g.vars._justforcedupdate = true
		g.vars._forceupdate = nil
	else
		g.vars._justforcedupdate = nil
		g.vars._forceupdate = nil

		if g.vars.nextupdate == nil then
			g.vars.nextupdate = 0
		end

		if (g.vars.nextupdate < 0) or (elapsed < g.vars.nextupdate) then return end
	end

	local skipagecheck = g.vars._skipagecheck
	local usecounters = g.vars._usecounters
	local maxlines = cfg.maxlines
	local historyoffset = 0

	if g.vars.browsinghistory then
		if g.vars.historyoffset == nil then
			g.vars.historyoffset = 0
		end

		historyoffset = g.vars.historyoffset
		maxlines = cfg.maxlinesScrollmode
	end

	if usecounters == nil then
		usecounters = cfg.filterduplicates
	end

	local counters = {}

	for i = 1, maxlines do
		counters[i] = 1

		if g.counters[i] == nil then
			g.counters[i] = {}
		end

		g.counters[i].active = false
		g.counters[i].caption = ""
	end

	local maxage = cfg.maxage
	local display = ""
	local count = 0
	local i = 0
	local lastID = 0
	local lastLine = ""
	local history = g.vars.consolehistory or {}

	while count < maxlines do
		if history[#history - i - historyoffset] then
			local line = history[#history - i - historyoffset]

			if skipagecheck or ((elapsed - line[2]) <= maxage) then
				if count == 0 then
					count = count + 1
					display = line[1]
				else
					if usecounters and (lastID > 0) and (lastID ~= line[3]) and (line[1] == lastLine) then
						counters[count] = counters[count] + 1
					else
						count = count + 1
						display = line[1] .. "\n" .. display
					end
				end

				lastLine = line[1]
				lastID = line[3]

				if skipagecheck then
					g.vars.nextupdate = -1
				else
					g.vars.nextupdate = line[2] + maxage
				end
			else
				break
			end

			i = i + 1
		else
			break
		end
	end

	if usecounters then
		for i = 1, #counters do
			if counters[i] ~= 1 then
				local counter = count - i + 1
				g.counters[counter].active = nil
				g.counters[counter].caption = counters[i] .. "x"
			end
		end
	end

	if count == 0 then
		g.vars.nextupdate = -1 --no update until new console line
		g.background.active = false
		g.lines.active = false
		g.vars._empty = true
		g.background.sy = (cfg.minlines * g.lines.fontsize + g.lines.margin * 2) - (g.lines.margin / 3.5)
	else
		g.background.active = nil --activate
		g.lines.active = nil --activate
		g.vars._empty = nil
		g.background.sy = (count * g.lines.fontsize + g.lines.margin * 2) - (g.lines.margin / 3.5)
	end

	g.lines.caption = display
	cache.dirty = true
end

function widget:Initialize()
	PassedStartupCheck = RedUIchecks()
	if not PassedStartupCheck then return end
	console = createconsole(Config.console)
	Spring.SendCommands("console 0")
	--Spring.SendCommands("inputtextgeo 0.26 0.73 0.02 0.028")
end

function widget:GameOver()
	gameOver = true
end

function widget:Shutdown()
	ui.Release(cache)
	Spring.SendCommands("console 1")
end

function widget:AddConsoleLine(lines, priority)
	lines = lines:match("^%[f=[0-9]+%] (.*)$") or lines
	local textcolor

	if not Config.console then
		Config.console = false
	end

	for line in lines:gmatch("[^\n]+") do
		local processedLine = processLine(line, console, Config.console, textcolor)

		if processedLine then
			textcolor = processedLine[4]
		end
	end

	clipHistory(console, true)
end
function widget:Update(dt)
	elapsed = elapsed + dt
	updateconsole(console, Config.console)
end

local function drawConsole()
	local bg, lines = console.background, console.lines
	local x, y = bg.px, vsy - bg.py
	local a, c, b = bg.alphamult or 1, bg.color, bg.border
	local right, bottom = x + bg.sx, y - bg.sy
	gl.Color(c[1], c[2], c[3], c[4] * a)
	gl.Rect(x, bottom, right, y)
	gl.Color(b[1], b[2], b[3], b[4] * a)
	gl.Rect(x, bottom, right, bottom + 1)
	gl.Rect(x, y - 1, right, y)
	gl.Rect(x, bottom + 1, x + 1, y - 1)
	gl.Rect(right - 1, bottom + 1, right, y - 1)
	gl.Color(1, 1, 1, 1)
	if lines.active == false then return end
	local size, margin = lines.fontsize, lines.margin
	gl.Text(lines.caption, x + margin + 0.375, y - margin - size - 0.375, size, "d")
	for i, counter in ipairs(console.counters) do
		if counter.active ~= false then
			gl.Color(1, 1, 1, 1)
			gl.Text(counter.caption, x - margin, y - margin - i * size, size, "rd")
		end
	end
	gl.Color(1, 1, 1, 1)
end

function widget:DrawScreen()
	if not console or Spring.IsGUIHidden() then return end
	local bg = console.background
	if not bg.alphamult and bg.active == false then return end
	if bg.alphamult or bg.wasclicked then
		cache.dirty = true
		return drawConsole()
	end
	if cache.dirty or cache.height ~= bg.sy then
		local x = math.floor(bg.px - 6 * console.lines.fontsize)
		local y = math.floor(vsy - bg.py - bg.sy - 2)
		ui.Cache(cache, drawConsole, x, y, math.ceil(bg.px + bg.sx + 2) - x, math.ceil(vsy - bg.py) - y)
		cache.dirty, cache.height = false, bg.sy
	end
	ui.DrawCached(cache)
end

--save/load stuff
--currently only position
--save config
function widget:GetConfigData()
	if PassedStartupCheck then
		local vsy = Screen.vsy
		Config.console.px = console.background.px
		Config.console.py = console.background.py

		return {
			Config = Config
		}
	end
end

--load config
function widget:SetConfigData(data)
	if data.Config ~= nil then
		--Config.console.px = data.Config.console.px 
		--Config.console.py = data.Config.console.py
	end
end
