function widget:GetInfo()
	return {
		name = "Give Unit Completion",
		desc = "Suggest unit names in /give and accept with Right",
		layer = 0,
		enabled = true,
	}
end

local keys = {}
for _, name in ipairs({"left", "home", "up", "down", "tab", "delete", "backspace", "right"}) do
	keys[name] = Spring.GetKeyCode(name)
end
local down = Spring.GetKeyState
local line, rightHeld, backTime
local panel
local blink = 0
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
	local labels, codeWidth, labelWidth = {}, 0, 0
	for i = 1, count do
		local code = names[i]
		labels[i] = UnitDefNames[code].humanName or ""
		codeWidth = math.max(codeWidth, gl.GetTextWidth(code) * font)
		labelWidth = math.max(labelWidth, gl.GetTextWidth(labels[i]) * font)
	end
	local width = math.max(200, codeWidth + labelWidth + 44)
	local suffix = names[1] ~= prefix and names[1]:sub(#prefix + 1)
	local start = x + gl.GetTextWidth("Say: " .. line) * size
	local caret = suffix and start + gl.GetTextWidth(suffix) * size + 1
	blink = 0
	panel = {
		names = names, labels = labels, count = count,
		left = math.max(0, math.min(x, w - width)), top = top, width = width,
		font = font, step = step, column = codeWidth + 30,
		more = count < #names and ("+ " .. (#names - count) .. " more"),
		suffix = suffix, caret = caret, start = start, x = x, y = y, size = size,
	}
end

-- Recoil keeps the chat buffer private. Mirror only a typed slash command
-- and leave all input and command execution to the native chat editor.
function widget:TextInput(text)
	if not Spring.IsUserWriting() or not Spring.IsCheatingEnabled() then return false end
	if line == nil then line = text:sub(1, 1) == "/" and "" or false end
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

function widget:Update(dt)
	if line == nil then return end
	if not Spring.IsUserWriting() or not Spring.IsCheatingEnabled() then
		line, panel, rightHeld, backTime = nil, nil, nil, nil
		return
	end
	if not line then return end
	if panel then blink = (blink + dt) % 1 end
	-- The native editor consumes key presses before LuaUI. Stop suggesting
	-- when navigation, history or paste could invalidate the mirrored text.
	local alt, ctrl = Spring.GetModKeyState()
	if alt or ctrl or down(keys.left) or down(keys.home) or down(keys.up)
			or down(keys.down) or down(keys.tab) or down(keys.delete) then
		line, panel = false, nil
		return
	end
	local back, right = down(keys.backspace), down(keys.right)
	if back and not backTime then
		line = line:sub(1, -2)
		refresh()
	elseif right and not rightHeld and panel and panel.suffix then
		local suffix = panel.suffix
		Spring.SendCommands("pastetext " .. suffix)
		line, panel = line .. suffix, nil
	end
	rightHeld = right
	backTime = back and ((backTime or 0) + dt) or nil
	-- OS key repeat is not exposed while the native editor owns the keyboard.
	if backTime and backTime > 0.25 then line, panel = false, nil end
end

function widget:DrawScreen()
	local p = panel
	if not p then return end
	if p.suffix then
		gl.Color(0.02, 0.04, 0.05, 1)
		gl.Rect(p.x - 6, p.top, p.caret + 10, p.y + p.size * 1.4)
	end
	if p.count > 0 then
		local x, top, right = p.left, p.top, p.left + p.width
		local bottom = top - (p.count + (p.more and 1 or 0)) * p.step - 8
		gl.Color(0.02, 0.04, 0.05, 0.91)
		gl.Rect(x, bottom, right, top)
		gl.Color(0.23, 0.33, 0.17, 0.85)
		gl.Rect(x, top - 4 - p.step, right, top - 4)
		gl.Color(0.75, 0.96, 0.42, 1)
		gl.Rect(x, top - 4 - p.step, x + 3, top - 4)
		local y = top - 4 - p.step / 2
		for i = 1, p.count do
			if i == 1 then gl.Color(0.83, 1, 0.56, 1) else gl.Color(1, 1, 1, 1) end
			gl.Text(p.names[i], x + 10, y, p.font, "vo")
			gl.Color(0.75, 0.8, 0.82, 1)
			gl.Text(p.labels[i], x + p.column, y, p.font, "vo")
			y = y - p.step
		end
		if p.more then gl.Text(p.more, x + 10, y, p.font - 2, "vo") end
	end
	gl.Color(1, 1, 1, 1)
end

-- Recoil draws its caret after DrawScreen. Cover it only during completion,
-- leaving the real insertion point at the end of the typed prefix.
function widget:DrawScreenPost()
	local p = panel
	if not p or not p.suffix then return end
	gl.Color(0.02, 0.04, 0.05, 1)
	gl.Rect(math.floor(p.start), p.top, p.caret + 10, p.y + p.size * 1.4)
	gl.Color(0.65, 0.65, 0.65, 1)
	gl.Text(p.suffix, p.start, p.y, p.size, "do")
	gl.Color(1, 1, 1, 0.65 + 0.35 * math.cos(blink * 2 * math.pi))
	gl.Rect(p.caret, p.y, p.caret + 2, p.y + p.size)
	gl.Color(1, 1, 1, 1)
end
