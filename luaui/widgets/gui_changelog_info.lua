
function widget:GetInfo()
return {
	name    = "Changelog Info",
	desc    = "Browse game changes",
	author  = "Floris",
	date    = "August 2015",
	layer   = -99990,
	enabled = true,
}
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local show = false
local loadedFontSize, font = 32

local sourceFile = "changelog.txt"

local bgMargin = 6

local changelogList
local screenHeight = 520-bgMargin-bgMargin
local screenWidth = 1050-bgMargin-bgMargin

local textareaMinLines = 10		-- wont scroll down more, will show at least this amount of lines 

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

local versions = {}
local changelogLines = {}
local totalChangelogLines = 0

function widget:ViewResize()
  vsx,vsy = Spring.GetViewGeometry()
  screenX = (vsx*0.5) - (screenWidth/2)
  screenY = (vsy*0.5) + (screenHeight/2)
  widgetScale = math.min(0.9*ui.Scale(vsx, vsy), vsx/1100, vsy/600)
  if changelogList then gl.DeleteList(changelogList) end
  changelogList = nil
end

local versionQuickLinks = {}

local function versionNumber(line)
	return line:match("^%s*%d+%.%d+%s*[-/=]>%s*(%d+%.%d+)")
end

local function DrawSidebar(x, y, width, height)
	gl.Color(0.13, 0.16, 0.18, 1)
	gl.Rect(x, y-height, x+width, y)
	versionQuickLinks = {}
	local current, capacity = 1, math.floor(height/30)
	while versions[current+1] and startLine >= versions[current+1] do current = current+1 end
	local first = math.max(1, math.min(current - math.floor(capacity/2), #versions-capacity+1))
	for i = first, math.min(#versions, first+capacity-1) do
		local line = versions[i]
		local top = y - (i-first)*30
		versionQuickLinks[i-first+1] = {x, top-30, x+width, top, line=line}
		local active = i == current
		if active then
			gl.Color(ui.accent)
			gl.Rect(x, top-30, x+2, top)
			gl.Color(1, 1, 1, 0.07)
			gl.Rect(x+2, top-30, x+width, top)
		end
		gl.Color(active and ui.accent or ui.muted)
		ui.Text(versionNumber(changelogLines[line]), x+width/2, top-15, 16, "cv")
	end
end

local function versionAt(x, y)
	x = vsx/2 + (x-vsx/2)/widgetScale
	y = vsy/2 + (y-vsy/2)/widgetScale
	for _, box in ipairs(versionQuickLinks) do
		if x >= box[1] and x <= box[3] and y >= box[2] and y < box[4] then return box end
	end
end

function DrawTextarea(x,y,width,height,scrollbar)
	local fontSizeTitle = 17
	local fontSizeDate = 13 * 0.8
	local fontSizeLine = 15 * 0.8
	local lineSeparator = 2
	local fontColorTitle, fontColorDate, fontColorLine = ui.accent, ui.green, ui.text
	local fontColorLineBullet = ui.accent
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
		local lineKey = startLine
		local j = 1
		while j < maxLines do	-- maxlines is not exact, just a failsafe
			if (lineSeparator+fontSizeTitle)*j > height then
				break;
			end
			if changelogLines[lineKey] == nil then
				break;
			end
			
			local line = changelogLines[lineKey]
			if line:match("^%d%d%d%d%-%d%d%-%d%d") or line:match("^%d%d?/%d%d/%d%d") then
				-- date line
				line = "  " .. line
				font:SetTextColor(fontColorDate)
				font:Print(line, x, y-(lineSeparator+fontSizeTitle)*j, fontSizeDate, "n")
			elseif versionNumber(line) then
				font:SetTextColor(fontColorTitle)
				font:Print(line, x-9, y-(lineSeparator+fontSizeTitle)*j, fontSizeTitle * 0.8, "n")
				
			else
				font:SetTextColor(fontColorLine)
				if line:match("^[-*]") then
					-- bulletpointed line
					local firstLetterPos = 2
					if line:match("^[-*] ") then
						firstLetterPos = 3
					end
					line = string.upper(string.sub(line, firstLetterPos, firstLetterPos))..string.sub(line, firstLetterPos+1)
					line, numLines = font:WrapText(line, (width - 40 - textRightOffset)*(loadedFontSize/fontSizeLine))
					if (lineSeparator+fontSizeTitle)*(j+numLines-1) > height then
						break;
					end
					font:SetTextColor(fontColorLineBullet)
					font:Print("   - ", x, y-(lineSeparator+fontSizeTitle)*j, fontSizeLine, "n")
					font:SetTextColor(fontColorLine)
					font:Print(line, x+26, y-(lineSeparator+fontSizeTitle)*j, fontSizeLine, "n")
				else
					-- line
					line = "  " .. line
					line, numLines = font:WrapText(line, (width-textRightOffset)*(loadedFontSize/fontSizeLine))
					if (lineSeparator+fontSizeTitle)*(j+numLines-1) > height then
						break;
					end
					font:Print(line, x, y-(lineSeparator+fontSizeTitle)*j, fontSizeLine, "n")
				end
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
	ui.Dialog(x-bgMargin, y-screenHeight-bgMargin, x+screenWidth+bgMargin, y+bgMargin, "Changes")
	DrawSidebar(x, y-headerHeight, 70, screenHeight-headerHeight)
	DrawTextarea(x+90, y-headerHeight-6, screenWidth-90, screenHeight-headerHeight-14, true)
	gl.Color(1,1,1,1)
end

-- Parse the reference only when first opened.
local function loadText()
	local data = (VFS.LoadFile(sourceFile) or ""):gsub("^\239\187\191", "")
	for line in (data .. "\n"):gmatch("(.-)\r?\n") do
		totalChangelogLines = totalChangelogLines + 1
		changelogLines[totalChangelogLines] = line
		if versionNumber(line) then versions[#versions+1] = totalChangelogLines end
	end
end

local function toggle(state)
	if state == nil then state = not show end
	if state == show then return end
	show = state
	if show then
		if not font then
			loadText()
			font = gl.LoadFont(LUAUI_DIRNAME.."Fonts/FreeSansBold.otf", loadedFontSize, 16, 2)
		end
		widgetHandler:UpdateCallIn("DrawScreen")
		widgetHandler:UpdateCallIn("IsAbove")
		widgetHandler:UpdateCallIn("GetTooltip")
	else
		widgetHandler:RemoveCallIn("DrawScreen")
		widgetHandler:RemoveCallIn("IsAbove")
		widgetHandler:RemoveCallIn("GetTooltip")
	end
end

function widget:DrawScreen()
	if spIsGUIHidden() then return end
	if not show then return end
	if not changelogList then changelogList = glCreateList(DrawWindow) end
	glPushMatrix()
		glTranslate(-(vsx * (widgetScale-1))/2, -(vsy * (widgetScale-1))/2, 0)
		glScale(widgetScale, widgetScale, 1)
		glCallList(changelogList)
		local link = versionAt(Spring.GetMouseState())
		if link then
			gl.Color(1, 1, 1, 0.08)
			gl.Rect(link[1], link[2], link[3], link[4])
			gl.Color(1, 1, 1, 1)
		end
	glPopMatrix()
end

function widget:KeyPress(key)
	if show and key == 27 then
		toggle(false)
		return true
	end
end

function widget:IsAbove(x, y)
	return show and not spIsGUIHidden() and math.abs(x-vsx/2) <= (screenWidth/2+bgMargin)*widgetScale
		and math.abs(y-vsy/2) <= (screenHeight/2+bgMargin)*widgetScale
end

function widget:GetTooltip(mx, my)
	if show and widget:IsAbove(mx,my) then
		return "Use the mouse wheel to scroll, or click a version to jump to it."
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
	return show and not spIsGUIHidden()
end

function widget:MouseRelease(x, y, button)
	local right = vsx/2 + (screenWidth/2 + bgMargin)*widgetScale
	local top = vsy/2 + (screenHeight/2 + bgMargin)*widgetScale
	if not self:IsAbove(x, y) or (x >= right - headerHeight*widgetScale and y >= top - headerHeight*widgetScale) then
		toggle(false)
	elseif button == 1 then
		local link = versionAt(x, y)
		if link then scrollTo(link.line) end
	end
	return -1
end

function widget:Initialize()
	if not VFS.FileExists(sourceFile) then
		widgetHandler:RemoveWidget(self)
		return
	end
	widgetHandler:RemoveCallIn("DrawScreen")
	widgetHandler:RemoveCallIn("IsAbove")
	widgetHandler:RemoveCallIn("GetTooltip")
	widget:ViewResize()
	WG.changelog = {toggle = toggle}
end

function widget:Shutdown()
	WG.changelog = nil
	if changelogList then glDeleteList(changelogList) end
	if font then gl.DeleteFont(font) end
end
