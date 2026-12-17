local cheats, writing, pressed, drawn, pasted
local rows, suffixEnd, caret
widget = {}
UnitDefNames = {armpb = {}, armpt = {}, armpw = {humanName = "Peewee"}, armgeo = {}, armgeo_mini = {}}
Spring = {
	IsCheatingEnabled = function() return cheats end,
	IsUserWriting = function() return writing end,
	GetModKeyState = function() return false, false end,
	GetKeyCode = function(key) return key end,
	GetKeyState = function(key) return key == pressed end,
	GetConfigString = function() return "" end,
	GetConfigInt = function(_, default) return default end,
	SendCommands = function(command)
		assert(not pasted and command:match("^pastetext "), command)
		pasted = command
	end,
}
gl = {
	GetViewSizes = function() return 1920, 1080 end,
	GetTextWidth = function(text) return #text end,
	Color = function() end,
	Rect = function(x, _, right)
		if right - x == 2 then caret = x end
	end,
	Text = function(text, x, y, size, options)
		if options == "do" then
			drawn = text
			suffixEnd = x + gl.GetTextWidth(text) * size
		else
			assert(y < 1080 * 0.73)
			rows[#rows + 1] = text
		end
	end,
}
dofile("luaui/widgets/gui_give_completion.lua")

local function frame(key)
	pressed, drawn, rows = key, nil, {}
	widget:Update(0.016)
	suffixEnd, caret = nil, nil
	widget:DrawScreen()
	widget:DrawScreenPost()
	if suffixEnd then
		assert(caret and caret > suffixEnd and caret <= suffixEnd + 2)
	else
		assert(not caret)
	end
	return drawn
end

local function typeLine(text)
	writing = false
	frame()
	writing, pasted = true, nil
	for c in text:gmatch(".") do
		assert(widget:TextInput(c) == false)
		frame()
	end
	return drawn
end

assert(not typeLine("/give armp"))
cheats = true
assert(not typeLine("hello /give armp"))
assert(not typeLine("/give unknown") and #rows == 0)
assert(not typeLine("/give armgeo"))
assert(rows[1] == "armgeo" and rows[3] == "armgeo_mini")
assert(typeLine("/give armp") == "w")
assert(rows[1] == "armpw" and rows[2] == "Peewee")
assert(rows[3] == "armpb" and rows[5] == "armpt" and #rows == 6)
assert(not frame("right") and pasted == "pastetext w")
assert(not frame("right") and #rows == 0)
assert(frame("backspace") == "w")
assert(not frame("left") and #rows == 0)
assert(typeLine("/give 10 armgeo_m") == "ini")
assert(#rows == 2 and rows[1] == "armgeo_mini")
assert(not frame("right") and pasted == "pastetext ini")
assert(typeLine("/give armg") == "eo")
writing = false
assert(not frame("right") and not pasted)
print("Give unit completion passed")
