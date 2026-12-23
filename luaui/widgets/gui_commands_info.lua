
function widget:GetInfo()
return {
	name    = "Commands info",
	desc    = "Browse available commands",
	author  = "Floris",
	date    = "August 2015",
	license = "Dental flush",
	layer   = -99990,
	enabled = false,
}
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local show = false
local loadedFontSize, font = 32


local sourceFile = "commandlist.txt"

local bgMargin = 6

local changelogList
local screenHeight = 520-bgMargin-bgMargin
local screenWidth = 1050-bgMargin-bgMargin

local textareaMinLines = 10		-- wont scroll down more, will show at least this amount of lines 

local closeButton = VFS.Include("LuaUI/Widgets/Include/CloseButton.lua")
local position = ui.WindowDrag()
local headerHeight = 42

local startLine = 1

local vsx,vsy = Spring.GetViewGeometry()
local screenX = (vsx*0.5) - (screenWidth/2)
local screenY = (vsy*0.5) + (screenHeight/2)
  
local spIsGUIHidden = Spring.IsGUIHidden
local glCreateList = gl.CreateList
local glCallList = gl.CallList
local glDeleteList = gl.DeleteList

local glPopMatrix = gl.PopMatrix
local glPushMatrix = gl.PushMatrix
local glTranslate = gl.Translate
local glScale = gl.Scale

local widgetScale = 1

local changelogLines = {}
local totalChangelogLines = 0

function widget:ViewResize()
  vsx,vsy = Spring.GetViewGeometry()
  screenX = (vsx*0.5) - (screenWidth/2)
  screenY = (vsy*0.5) + (screenHeight/2)
  widgetScale = math.min(0.9*ui.Scale(vsx, vsy), vsx/1100, vsy/600)
  local halfW = (screenWidth/2 + bgMargin)*widgetScale
  local halfH = (screenHeight/2 + bgMargin)*widgetScale
  position:SetBounds(vsx, vsy, vsx/2-halfW, vsy/2-halfH, vsx/2+halfW, vsy/2+halfH)
  if changelogList then gl.DeleteList(changelogList) end
  changelogList = nil
end

local myTeamID = Spring.GetMyTeamID()
local amNewbie = (Spring.GetTeamRulesParam(myTeamID, 'isNewbie') == 1)
local gameStarted = (Spring.GetGameFrame()>0)
function widget:GameStart()
    gameStarted = true
end

-- Preserve the standalone launcher when the top bar is disabled.
local function launcherAt(x, y)
	return not WG.topbar and x >= vsx*0.05 and x <= vsx*0.05+85*widgetScale
		and y >= 0 and y <= 21*widgetScale
end

function DrawTextarea(x,y,width,height,scrollbar)
	local fontSizeTitle = 17
	local fontSizeLine = 15 * 0.8
	local fontColorLine = ui.text
	local fontColorCommand = ui.accent
	local textRightOffset = 26
	local maxLines = math.floor((height-5)/fontSizeLine)
	local numLines
	if scrollbar and totalChangelogLines > maxLines then
		local track = height-12
		local bar = math.max(12, track * maxLines / totalChangelogLines)
		local yTop = y-6 - (track-bar)*(startLine-1)/math.max(1,totalChangelogLines-textareaMinLines-1)
		gl.Color(0.04, 0.06, 0.07, 1)
		gl.Rect(x+width-14, y-height+6, x+width-8, y-6)
		gl.Color(ui.accent)
		gl.Rect(x+width-14, yTop-bar, x+width-8, yTop)
	end

	-- draw textarea
	if totalChangelogLines > 0 then
		font:Begin()
		font:SetOutlineColor(0, 0, 0, 1)
		local lineKey = startLine
		local j = 1
		while j < maxLines do	-- maxlines is not exact, just a failsafe
			if (fontSizeTitle)*j > height then
				break;
			end
			if changelogLines[lineKey] == nil then
				break;
			end
			
			local line = changelogLines[lineKey]
			local cmd, descr = line:match("^(/%S+)%s*(.*)$")
			if cmd then
				descr, numLines = font:WrapText(descr, (width - 250 - textRightOffset)*(loadedFontSize/fontSizeLine))
				if (fontSizeTitle)*(j+numLines-1) > height then 
					break;
				end
				
				font:SetTextColor(fontColorCommand)
				font:Print(cmd, x+20, y-fontSizeTitle*j, fontSizeLine, "no")
				
				font:SetTextColor(fontColorLine)
				font:Print(descr, x+230, y-fontSizeTitle*j, fontSizeLine, "no")
				j = j + (numLines - 1)
			else
				-- line
				font:SetTextColor(fontColorLine)
				line = "  " .. line
				line, numLines = font:WrapText(line, (width-textRightOffset)*(loadedFontSize/fontSizeLine))
				if (fontSizeTitle)*(j+numLines-1) > height then 
					break;
				end
				font:Print(line, x, y-(fontSizeTitle)*j, fontSizeLine, "no")
				j = j + (numLines - 1)
			end

			j = j + 1
			lineKey = lineKey + 1
		end
		font:End()
	end
end


function DrawWindow()
	local x, y = screenX, screenY
	ui.Dialog(x-bgMargin, y-screenHeight-bgMargin, x+screenWidth+bgMargin, y+bgMargin, "Commands")
	DrawTextarea(x, y-headerHeight-6, screenWidth, screenHeight-headerHeight-14, true)
	gl.Color(1,1,1,1)
end

-- Parse the reference only when first opened.
local function loadText()
	local data = (VFS.LoadFile(sourceFile) or ""):gsub("^\239\187\191", "")
	for line in (data .. "\n"):gmatch("(.-)\r?\n") do
		totalChangelogLines = totalChangelogLines + 1
		changelogLines[totalChangelogLines] = line
	end
end

local function toggle(state)
	if state == nil then state = not show end
	if state == show then return end
	show = state
	position:Stop()
	if show then
		if not font then
			loadText()
			font = gl.LoadFont(LUAUI_DIRNAME.."Fonts/FreeSansBold.otf", loadedFontSize, 3, 25)
		end
		widgetHandler:UpdateCallIn("DrawScreen")
		widgetHandler:UpdateCallIn("IsAbove")
		widgetHandler:UpdateCallIn("GetTooltip")
	else
		if WG.topbar then
			widgetHandler:RemoveCallIn("DrawScreen")
			widgetHandler:RemoveCallIn("IsAbove")
			widgetHandler:RemoveCallIn("GetTooltip")
		end
	end
end

function widget:DrawScreen()
	if spIsGUIHidden() then return end
	if amNewbie and not gameStarted then return end
	if not show and not WG.topbar then
		ui.Button(vsx*0.05, 0, vsx*0.05+85*widgetScale, 21*widgetScale)
		ui.Text("Commands", vsx*0.05+42.5*widgetScale, 10.5*widgetScale, 13*widgetScale, "cv", ui.accent)
		gl.Color(1,1,1,1)
	end
	if not show then return end
	if not changelogList then changelogList = glCreateList(DrawWindow) end
	glPushMatrix()
		glTranslate(position.x - vsx*(widgetScale-1)/2, position.y - vsy*(widgetScale-1)/2, 0)
		glScale(widgetScale, widgetScale, 1)
		glCallList(changelogList)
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
	if not show then return launcherAt(x, y) end
	return show and not spIsGUIHidden() and position:Contains(x, y)
end

function widget:GetTooltip(mx, my)
	if show and widget:IsAbove(mx,my) then
		return "Use the mouse wheel to scroll. Right-click to close."
	end
end

local function scrollTo(line)
	line = math.max(1, math.min(math.floor(line), totalChangelogLines-textareaMinLines))
	if line == startLine then return end
	startLine = line
	if changelogList then glDeleteList(changelogList) end
	changelogList = nil
end

function widget:MouseWheel(up, value)
	if not show or spIsGUIHidden() then return false end
	scrollTo(startLine - value*3)
	return true
end

function widget:MousePress(x, y, button)
	if amNewbie and not gameStarted then return false end
	if not show then return not spIsGUIHidden() and launcherAt(x, y) end
	if spIsGUIHidden() then return false end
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
	if not show then
		if launcherAt(x, y) then toggle(true) end
		return -1
	end
	if not self:IsAbove(x, y) then return -1 end
	if closeButton.IsOver(position.right+position.x, position.top+position.y, headerHeight*widgetScale, x, y) then
		toggle(false)
	elseif button == 3 then
		toggle(false)
	end
	return -1
end

function widget:Initialize()
	if not VFS.FileExists(sourceFile) then
		widgetHandler:RemoveWidget(self)
		return
	end
	if WG.topbar then
		widgetHandler:RemoveCallIn("DrawScreen")
		widgetHandler:RemoveCallIn("IsAbove")
		widgetHandler:RemoveCallIn("GetTooltip")
	end
	widget:ViewResize()
	WG.commands = {toggle = toggle}
end

function widget:Shutdown()
	WG.commands = nil
	if changelogList then glDeleteList(changelogList) end
	if font then gl.DeleteFont(font) end
end
