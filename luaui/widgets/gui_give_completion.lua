function widget:GetInfo()
	return {
		name = "Give Unit Completion",
		desc = "Select /give units with Up/Down and accept with Right",
		layer = 0,
		enabled = true,
	}
end

local line, panel, context, document, keys, shown
local cache = {}

local function candidates(prefix)
	if cache[prefix] then return cache[prefix] end
	local names = {}
	for name in pairs(UnitDefNames) do
		if name:find(prefix, 1, true) == 1 then
			names[#names + 1] = name
		end
	end
	-- Prefer short names, breaking ties alphabetically except for Peewee.
	table.sort(names, function(a, b)
		if prefix == "armp" and (a == "armpw" or b == "armpw") then return a ~= b and a == "armpw" end
		if #a ~= #b then return #a < #b end
		return a < b
	end)
	if #names > 0 then cache[prefix] = names end
	return names
end

local function layout(p)
	local font = p.font
	local codeWidth, labelWidth = 0, 0
	for i = 1, p.count do
		local code = p.names[p.first + i - 1]
		local label = UnitDefNames[code].humanName or ""
		p.labels[i] = label
		codeWidth = math.max(codeWidth, gl.GetTextWidth(code) * font)
		labelWidth = math.max(labelWidth, gl.GetTextWidth(label) * font)
	end
	p.width = math.max(200, codeWidth + labelWidth + 44)
	p.column = codeWidth + 30
	p.left = math.max(0, math.min(p.x, p.screenWidth - p.width))
end

local function refresh()
	panel = nil
	local prefix = line:match("^/give%s+([%w_]+)$") or line:match("^/give%s+%d+%s+([%w_]+)$")
	if not prefix then return end
	prefix = prefix:lower()
	local names = candidates(prefix)
	if #names == 0 or (#names == 1 and names[1] == prefix) then return end

	local geo = Spring.GetConfigString("InputTextGeo", "")
	local left, bottom = geo:match("^(%S+)%s+(%S+)")
	local w, h = gl.GetViewSizes()
	local size = Spring.GetConfigInt("FontSize", 23)
	local x, y = w * (tonumber(left) or 0.26), h * (tonumber(bottom) or 0.73)
	local font = math.max(12, math.floor(size * 0.7))
	local step = font + 5
	local top = y - 6
	local count = math.min(#names, 11, math.max(0, math.floor((top - 12) / step)))
	if count < #names then count = math.max(0, count - 1) end
	if count == 0 then return end
	panel = {
		names = names, labels = {}, count = count, first = 1, selected = 1,
		x = x, screenWidth = w, top = top, font = font, step = step,
		more = count < #names and ("+ " .. (#names - count) .. " more"),
		prefixLength = #prefix,
	}
	layout(panel)
end

local function move(p, step)
	p.selected = (p.selected - 1 + step) % #p.names + 1
	local first = math.max(p.selected - p.count + 1, math.min(p.first, p.selected))
	if first ~= p.first then
		p.first = first
		layout(p)
	end
end

-- Native chat consumes key presses before LuaUI. A non-interactive RmlUi
-- document receives each key repeat before chat, including held Backspace.
local function onKey(event)
	if not line or not Spring.IsUserWriting() or not Spring.IsCheatingEnabled() then return end
	local key = event.parameters.key_identifier
	local alt, ctrl = Spring.GetModKeyState()
	if key == keys.RETURN or key == keys.NUMPADENTER or key == keys.ESCAPE then
		line, panel = nil, nil
	elseif alt or ctrl or key == keys.LEFT or key == keys.HOME or key == keys.TAB then
		line, panel = false, nil
	elseif key == keys.BACK then
		line = line:sub(1, -2)
		refresh()
	elseif key == keys.UP or key == keys.DOWN then
		if not panel then
			line = false
			return
		end
		event:StopPropagation()
		move(panel, key == keys.UP and -1 or 1)
	elseif key == keys.RIGHT and panel then
		event:StopPropagation()
		local suffix = panel.names[panel.selected]:sub(panel.prefixLength + 1)
		if suffix ~= "" then Spring.SendCommands("pastetext " .. suffix) end
		line, panel = line .. suffix, nil
	end
end

local function openInput()
	if not document then
		if not RmlUi or not RmlUi.key_identifier then return false end
		keys = type(RmlUi.key_identifier) == "function" and RmlUi.key_identifier() or RmlUi.key_identifier
		context = RmlUi.CreateContext("ta_give_input")
		document = context and context:LoadDocument("LuaUI/Widgets/Include/GiveInput.rml", widget)
		if not document then return false end
		document:AddEventListener("keydown", onKey)
	end
	document:Show()
	shown = true
	return true
end

function widget:Shutdown()
	if context then RmlUi.RemoveContext(context) end
end

function widget:TextInput(text)
	if not Spring.IsUserWriting() or not Spring.IsCheatingEnabled() then return false end
	if line == nil then
		line = text:sub(1, 1) == "/" and openInput() and "" or false
	end
	if line then
		line = line .. text
		if line:sub(1, 5) ~= ("/give"):sub(1, #line) then
			line, panel = false, nil
		else
			refresh()
		end
	end
	return false
end

function widget:Update()
	if line ~= nil and (not Spring.IsUserWriting() or not Spring.IsCheatingEnabled()) then
		line, panel = nil, nil
	end
	if shown and not line then
		document:Hide()
		shown = false
	end
end

function widget:DrawScreen()
	local p = panel
	if not p then return end
	local x, top, right = p.left, p.top, p.left + p.width
	local bottom = top - (p.count + (p.more and 1 or 0)) * p.step - 8
	gl.Color(0.02, 0.04, 0.05, 0.91)
	gl.Rect(x, bottom, right, top)
	gl.Color(0.23, 0.33, 0.17, 0.85)
	local rowTop = top - 4 - (p.selected - p.first) * p.step
	gl.Rect(x, rowTop - p.step, right, rowTop)
	gl.Color(0.75, 0.96, 0.42, 1)
	gl.Rect(x, rowTop - p.step, x + 3, rowTop)
	local y = top - 4 - p.step / 2
	for i = 1, p.count do
		local index = p.first + i - 1
		if index == p.selected then gl.Color(0.83, 1, 0.56, 1) else gl.Color(1, 1, 1, 1) end
		gl.Text(p.names[index], x + 10, y, p.font, "vo")
		gl.Color(0.75, 0.8, 0.82, 1)
		gl.Text(p.labels[i], x + p.column, y, p.font, "vo")
		y = y - p.step
	end
	if p.more then gl.Text(p.more, x + 10, y, p.font - 2, "vo") end
	gl.Color(1, 1, 1, 1)
end
