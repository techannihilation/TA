
function widget:GetInfo()
return {
	name    = "Keybind/Mouse Info",
	desc    = "Provides information on the controls",
	author  = "Bluestone",
	date    = "April 2015",
	license = "Mouthwash",
	layer   = -99990,
	enabled = true,
}
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local show = false
local keybinds
local bgMargin = 6

local screenHeight = 520-bgMargin-bgMargin
local screenWidth = 1050-bgMargin-bgMargin

local closeButton = VFS.Include("LuaUI/Widgets/Include/CloseButton.lua")
local position = ui.WindowDrag()
local headerHeight = 42

local spIsGUIHidden = Spring.IsGUIHidden
local glCreateList = gl.CreateList
local glCallList = gl.CallList
local glDeleteList = gl.DeleteList

local glPopMatrix = gl.PopMatrix
local glPushMatrix = gl.PushMatrix
local glTranslate = gl.Translate
local glScale = gl.Scale

local widgetScale = 1
local vsx,vsy = Spring.GetViewGeometry()
local screenX = (vsx*0.5) - (screenWidth/2)
local screenY = (vsy*0.5) + (screenHeight/2)
  
function widget:ViewResize()
  vsx,vsy = Spring.GetViewGeometry()
  screenX = (vsx*0.5) - (screenWidth/2)
  screenY = (vsy*0.5) + (screenHeight/2)
  widgetScale = ui.ReferenceScale(vsx, vsy) * 1.177
  local halfW = (screenWidth/2 + bgMargin)*widgetScale
  local halfH = (screenHeight/2 + bgMargin)*widgetScale
  position:SetBounds(vsx, vsy, vsx/2-halfW, vsy/2-halfH, vsx/2+halfW, vsy/2+halfH)
  if keybinds then gl.DeleteList(keybinds) end
  keybinds = nil
end

include("configs/techa_hotkeyinfo.lua")

local function DrawTextTable(rows, x, y)
	for i, row in ipairs(rows) do
		local yPos = y - (i-1)*12
		if row.title then
			gl.Color(ui.text)
			ui.Text(row[1], x, yPos+1, 14)
		elseif not row.blankLine then
			local key = string.upper(row[1])
			local label = row[2] or ""
			local size = math.min(12.5, 308 / math.max(1, ui.Width(key, 1) + ui.Width(label, 1)))
			gl.Color(ui.accent)
			ui.Text(key, x, yPos, size)
			gl.Color(ui.muted)
			ui.Text(label, x + ui.Width(key, size) + 10, yPos, size)
		end
	end
end

function DrawWindow()
	local x, y = screenX, screenY
	ui.Dialog(x-bgMargin, y-screenHeight-bgMargin, x+screenWidth+bgMargin, y+bgMargin, "Keys")
	gl.Color(1, 1, 1, 0.1)
	for col = 1, 2 do
		local left = x + 346*col
		gl.Rect(left, y-screenHeight+38, left+1, y-headerHeight-4)
	end
	DrawTextTable(General, x+14, y-headerHeight-16)
	DrawTextTable(Units_I_II, x+360, y-headerHeight-16)
	DrawTextTable(Units_III, x+706, y-headerHeight-16)
	gl.Color(ui.muted)
	ui.Text("These keybinds are set by default. If you remove/replace hotkey widgets, or use your own uikeys, they might stop working!", x+14, y-screenHeight+12, 12.5)
	gl.Color(1, 1, 1, 1)
end

local function toggle(state)
	if state == nil then state = not show end
	if state == show then return end
	show = state
	position:Stop()
	if show then
		widgetHandler:UpdateCallIn("DrawScreen")
		widgetHandler:UpdateCallIn("IsAbove")
	else
		widgetHandler:RemoveCallIn("DrawScreen")
		widgetHandler:RemoveCallIn("IsAbove")
	end
end

function widget:DrawScreen()
	if not show or spIsGUIHidden() then return end
	if not keybinds then keybinds = glCreateList(DrawWindow) end
	glPushMatrix()
		glTranslate(position.x - vsx*(widgetScale-1)/2, position.y - vsy*(widgetScale-1)/2, 0)
		glScale(widgetScale, widgetScale, 1)
		glCallList(keybinds)
	glPopMatrix()
	closeButton.DrawHover(position.right+position.x, position.top+position.y, headerHeight*widgetScale, Spring.GetMouseState())
end

function widget:KeyPress(key)
	if show and key == 27 then
		toggle(false)
		return true
	end
end

function widget:IsAbove(x, y)
	return show and not spIsGUIHidden() and position:Contains(x, y)
end

function widget:MousePress(x, y, button)
	if not show or spIsGUIHidden() then return false end
	if button == 2 then position:Start(x, y) end
	return true
end

function widget:MouseMove(x, y)
	position:Move(x, y)
end

function widget:MouseRelease(x, y, button)
	if button == 2 then
		position:Stop()
		return -1
	end
	if not self:IsAbove(x, y) then return -1 end
	if closeButton.IsOver(position.right+position.x, position.top+position.y, headerHeight*widgetScale, x, y) then
		toggle(false)
	end
	return -1
end

function widget:Initialize()
	widgetHandler:RemoveCallIn("DrawScreen")
	widgetHandler:RemoveCallIn("IsAbove")
	widget:ViewResize()
	WG.keybinds = {toggle = toggle}
end

function widget:Shutdown()
	WG.keybinds = nil
    if keybinds then
        glDeleteList(keybinds)
        keybinds = nil
    end
end
