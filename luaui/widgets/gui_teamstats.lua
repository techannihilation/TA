function widget:GetInfo()
	return {
		name      = "TeamStats",
		desc      = "Shows game stats.",
		author    = "",
		version   = "",
		date      = "",
		license   = "",
		layer     = -99990,
		enabled   = true,
	}
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local closeButton = VFS.Include("LuaUI/Widgets/Include/CloseButton.lua")
local vsx, vsy = gl.GetViewSizes()
local widgetScale = ui.ReferenceScale(vsx, vsy)
local fontSize = 22 -- row spacing, independent of the text height
local fontSizePercentage = 0.66
local update = 30 -- in frames
local replaceEndStats = false
local oddLineColour = {0.11, 0.14, 0.15, 1}
local evenLineColour = {0.13, 0.16, 0.18, 1}

local header = {
	"frame",
	"damageDealt",
	"damageReceived",
	"unitsProduced",
--	"unitsReceived",
--	"unitsSent",
--	"unitsCaptured",
--	"unitsOutCaptured",
	"unitsKilled",
	"unitsDied",
	"damageEfficiency",
--	"killEfficiency",
	"aggressionLevel",
--	"metalUsed",
	"metalProduced",
	"metalExcess",
--	"metalReceived",
--	"metalSent",
--	"energyUsed",
	"energyProduced",
	"energyExcess",
--	"energyReceived",
--	"energySent",
--	"resourcesUsed",
--	"resourcesProduced",
--	"resourcesExcess",
--	"resourcesReceived",
--	"resourcesSent",
}

local headerRemap = {
	frame = {" ","Player"},
	metalUsed = {"Metal","Used"},
	metalProduced = {"Metal","Produced"},
	metalExcess = {"Metal","Excess"},
	metalReceived = {"Metal","Received"},
	metalSent = {"Metal","Sent"},
	energyUsed = {"Energy","Used"},
	energyProduced = {"Energy","Produced"},
	energyExcess = {"Energy","Excess"},
	energyReceived = {"Energy","Received"},
	energySent = {"Energy","Sent"},
	damageDealt = {"Damage","Dealt"},
	damageReceived = {"Damage","Received"},
	damageEfficiency = {"Damage","Efficiency"},
	unitsProduced = {"Units","Produced"},
	unitsDied = {"Units","Died"},
	unitsReceived = {"Units","Received"},
	unitsSent = {"Units","Sent"},
	unitsCaptured = {"Units","Captured"},
	unitsOutCaptured = {"Units","OutCaptured"},
	unitsKilled = {"Units","Killed"},
	resourcesUsed = {"Resources","Used"},
	resourcesProduced = {"Resources","Produced"},
	resourcesExcess = {"Resources","Excess"},
	resourcesReceived = {"Resources","Received"},
	resourcesSent = {"Resources","Sent"},
	killEfficiency = {"Killing","Efficiency"},
	aggressionLevel = {"Aggression","Level"},
}

local guiData = {
	mainPanel = {
		visible = false,
	},
}

local glRect	= gl.Rect
local glColor	= gl.Color
local glText	= ui.Text
local glCreateList = gl.CreateList
local glCallList = gl.CallList
local glDeleteList = gl.DeleteList
local glBeginText = gl.BeginText
local glEndText = gl.EndText

local GetGaiaTeamID			= Spring.GetGaiaTeamID
local GetAllyTeamList		= Spring.GetAllyTeamList
local GetTeamList			= Spring.GetTeamList
local GetTeamStatsHistory	= Spring.GetTeamStatsHistory
local GetTeamColor			= Spring.GetTeamColor
local GetTeamInfo			= Spring.GetTeamInfo
local GetPlayerInfo			= Spring.GetPlayerInfo
local IsGUIHidden			= Spring.IsGUIHidden
local GetMouseState			= Spring.GetMouseState
local GetGameFrame			= Spring.GetGameFrame
local min					= math.min
local max					= math.max
local ceil					= math.ceil
local floor					= math.floor
local abs					= math.abs
local huge					= math.huge
local sort					= table.sort
local log10					= math.log10
local round					= math.round
local char					= string.char
local format				= string.format
local SIsuffixes = {"p","n","u","m","","k","M","G","T"}


local function DisableCallIns()
	widgetHandler:RemoveCallIn("DrawScreen")
	widgetHandler:RemoveCallIn("IsAbove")
	widgetHandler:RemoveCallIn("GameFrame")
end

local function UpdateCallIns()
	widgetHandler:UpdateCallIn("DrawScreen")
	widgetHandler:UpdateCallIn("IsAbove")
	widgetHandler:UpdateCallIn("GameFrame")
end

function roundNumber(num,useFirstDecimal)
	return useFirstDecimal and format("%0.1f",round(num,1)) or round(num)
end

function convertSIPrefix(value,thresholdmodifier,noSmallValues,useFirstDecimal)
	if value == 0 or not value then
		return value
	end
	local halfScale = ceil(#SIsuffixes/2)
	if useFirstDecimal then
		useFirstDecimal = useFirstDecimal + halfScale
	end
	useFirstDecimal = useFirstDecimal or #SIsuffixes+1
	local sign = value > 0
	value = abs(value)
	thresholdmodifier = thresholdmodifier or 1
	local startIndex = 1
	if noSmallValues then
		startIndex = halfScale
	end
	local baseVal = 10^(-12)
	local retVal = ""
	for i=startIndex, #SIsuffixes do
		local tenPower = baseVal*10^(3*(i-1))
		local compareVal = baseVal*10^(3*i) * thresholdmodifier
		if value < compareVal then
			retVal = roundNumber(value/tenPower,i>=useFirstDecimal) .. SIsuffixes[i]
			break
		end
	end
	if not sign then
		retVal = "-" .. retVal
	end
	return retVal
end

function colorToChar(colorarray)
	return char(255,min(max(floor(colorarray[1]*255),1),255),min(max(floor(colorarray[2]*255),1),255),min(max(floor(colorarray[3]*255),1),255))
end

local teamData={}
local maxColumnTextSize = 0
local columnSize = 0
local prevNumLines = 0
local textDisplayList
local backgroundDisplayList
local teamControllers = {}
local gameStarted

for _, key in ipairs(header) do
	local data = headerRemap[key]
	maxColumnTextSize = max(ui.Width(data[1],1),maxColumnTextSize)
	maxColumnTextSize = max(ui.Width(data[2],1),maxColumnTextSize)
end

local sortVar = "damageDealt"
local sortAscending = false

local numColumns = #header


function widget:SetConfigData(data)
	sortVar = data.sortVar or sortVar
	sortAscending = data.sortAscending or sortAscending
end

function widget:GetConfigData(data)
	return{
		sortVar = sortVar,
		sortAscending = sortAscending,
	}
end


local position = ui.WindowDrag()

local function fitTable(rows)
	-- Reserve two column widths for the player name and fit large matches.
	local box = guiData.mainPanel.absSizes
	local width = min(934*widgetScale, vsx*0.94)
	columnSize = width / (numColumns + 1)
	fontSize = min(22*widgetScale, (vsy-118*widgetScale)/max(rows, 1))
	local height = rows*fontSize
	box.x.min, box.x.max, box.x.length = (vsx-width)/2, (vsx+width)/2, width
	box.y.min = (vsy-height-42*widgetScale)/2
	box.y.max, box.y.length = box.y.min+height, height
	position:SetBounds(vsx, vsy, box.x.min, box.y.min, box.x.max, box.y.max+42*widgetScale)
end

function widget:ViewResize(viewSizeX, viewSizeY)
	vsx,vsy = viewSizeX, viewSizeY
	widgetScale = ui.ReferenceScale(vsx, vsy)
	guiData.mainPanel.absSizes = {x={}, y={}}
	if guiData.mainPanel.visible then
		widget:GameFrame(GetGameFrame(),true)
	end
end

function widget:Initialize()
	guiData.mainPanel.visible = false
	DisableCallIns()
	widget:ViewResize(widgetHandler:GetViewSizes())
	WG.teamstats = {}
	WG.teamstats.toggle = function(state)
		if state == nil then state = not guiData.mainPanel.visible end
		if state == guiData.mainPanel.visible then return end
		guiData.mainPanel.visible = state
		position:Stop()
		if state then
			UpdateCallIns()
			widget:GameFrame(GetGameFrame(),true)
		else
			DisableCallIns()
		end
	end
end

function widget:KeyPress(key)
	if guiData.mainPanel.visible and key == 27 then
		WG.teamstats.toggle(false)
		return true
	end
end

function widget:Shutdown()
	WG.teamstats = nil
	if textDisplayList then glDeleteList(textDisplayList) end
	if backgroundDisplayList then glDeleteList(backgroundDisplayList) end
end

function compareAllyTeams(a,b)
	if sortAscending then
		return a[#a][sortVar] < b[#b][sortVar]
	else
		return a[#a][sortVar] > b[#b][sortVar]
	end
end

function compareTeams(a,b)
	if sortAscending then
		return a[sortVar] < b[sortVar]
	else
		return a[sortVar] > b[sortVar]
	end
end

function widget:PlayerChanged()
	if guiData.mainPanel.visible then widget:GameFrame(GetGameFrame(),true) end
end

function widget:GameFrame(n,forceupdate)
	if n > 0 then
		gameStarted = true
	end
	if not forceupdate and (not guiData.mainPanel.visible or n%update ~= 0) then
		return
	end
	teamData = {}
	local totalNumLines = 2
	local allyInsertCount = 1
	for _,allyTeamID in ipairs(GetAllyTeamList()) do
		local allyVec = {}
		local allyTotal = {}
		local teamInsertCount = 1
		for _,teamID in ipairs(GetTeamList(allyTeamID)) do
			if teamID ~= GetGaiaTeamID() then
				local range = GetTeamStatsHistory(teamID)
				local history = range and GetTeamStatsHistory(teamID,range)
				if history and #history > 0 then
					history = history[#history]
					history.resourcesProduced = history.metalProduced + history.energyProduced/60
					history.resourcesUsed = history.metalUsed + history.energyUsed/60
					history.resourcesExcess = history.metalExcess + history.energyExcess/60
					history.resourcesSent = history.metalSent + history.energySent/60
					history.resourcesReceived = history.metalReceived + history.energyReceived/60
					for varName,value in pairs(history) do
						allyTotal[varName] = (allyTotal[varName] or 0 ) + value
					end
					history.time = nil
					local teamColor = {GetTeamColor(teamID)}
					local _,leader,isDead = GetTeamInfo(teamID)
					local playerName,isActive = GetPlayerInfo(leader)
					if gameStarted ~= nil then
						if not playerName then
							playerName = teamControllers[teamID] or "gone"
						else
							teamControllers[teamID] = playerName
						end
						if isDead then
							playerName = playerName .. " (dead)"
						elseif not isActive then
							playerName = playerName .. " (gone)"
						end
					end
					if history.damageReceived ~= 0 then
						history.damageEfficiency = (history.damageDealt/history.damageReceived)*100
					else
						history.damageEfficiency = huge
					end
					local totalRes = history.resourcesProduced + history.resourcesReceived
					if totalRes ~= 0 and history.damageDealt ~= 0 then
						history.aggressionLevel = round(10*log10(history.damageDealt/totalRes))
					else
						history.aggressionLevel = -huge
					end
					if history.unitsDied ~= 0 then
						history.killEfficiency = (history.unitsKilled/history.unitsDied)*100
					else
						history.killEfficiency = huge
					end
					history.frame = colorToChar(teamColor) .. (playerName or ("Team " .. teamID))

					allyVec[teamInsertCount] = history
					totalNumLines = totalNumLines + 1
					teamInsertCount = teamInsertCount + 1
				end
			end
		end
		if teamInsertCount ~= 1 then
			sort(allyVec,compareTeams)
			if teamInsertCount > 2 then
				allyTotal.frame = "      "
				allyTotal.time = nil
				if allyTotal.damageReceived ~= 0 then
					allyTotal.damageEfficiency = (allyTotal.damageDealt/allyTotal.damageReceived)*100
				else
					allyTotal.damageEfficiency = huge
				end
				local totalRes = allyTotal.resourcesProduced + allyTotal.resourcesReceived
				if totalRes ~= 0 and allyTotal.damageDealt ~= 0 then
					allyTotal.aggressionLevel = round(10*log10(allyTotal.damageDealt/totalRes))
				else
					allyTotal.aggressionLevel = -huge
				end
				if allyTotal.unitsDied ~= 0 then
					allyTotal.killEfficiency = (allyTotal.unitsKilled/allyTotal.unitsDied)*100
				else
					allyTotal.killEfficiency = huge
				end
				totalNumLines = totalNumLines + 1
				allyVec[teamInsertCount] = allyTotal
			end
			teamData[allyInsertCount] = allyVec
			if allyInsertCount > 1 then totalNumLines = totalNumLines + 1 end
			allyInsertCount = allyInsertCount + 1
		end
	end
	sort(teamData,compareAllyTeams)
	totalNumLines = max(3, totalNumLines)
	if forceupdate or totalNumLines ~= prevNumLines then
		fitTable(totalNumLines)
		prevNumLines = totalNumLines
		if backgroundDisplayList then glDeleteList(backgroundDisplayList) end
		backgroundDisplayList = glCreateList(ReGenerateBackgroundDisplayList)
	end
	if textDisplayList then glDeleteList(textDisplayList) end
	textDisplayList = glCreateList(ReGenerateTextDisplayList)
end


function widget:GameOver()
	if replaceEndStats then
		WG.teamstats.toggle(true)
		Spring.SendCommands("endgraph 0")
	end
end


function widget:IsAbove(x,y)
	if not guiData.mainPanel.visible or IsGUIHidden() then return false end
	local box = guiData.mainPanel.absSizes
	x, y = x-position.x, y-position.y
	if x >= box.x.min and x <= box.x.max and y >= box.y.min and y <= box.y.max+42*widgetScale then
		if y > box.y.max then
			return x >= box.x.max-42*widgetScale and "close" or "header"
		end
		return "mainPanel"
	end
	return false
end

function widget:MousePress(mx,my,button)
	if not guiData.mainPanel.visible or IsGUIHidden() then return false end
	if button == 2 then position:Start(mx,my) end
	return true
end

function widget:MouseMove(mx,my)
	position:Move(mx,my)
end

function widget:MouseRelease(mx,my,button)
	if button == 2 then position:Stop() end
	if button ~= 1 then return -1 end
	local boxType = self:IsAbove(mx,my)
	if boxType == "close" then
		WG.teamstats.toggle(false)
	elseif boxType == "mainPanel" then
		local line, column = getLineAndColumn(mx,my)
		if line <= 2 then
			local newSort = header[column]
			if sortVar == newSort then sortAscending = not sortAscending end
			sortVar = newSort
			self:GameFrame(GetGameFrame(),true)
		end
	end
	return -1
end


function getLineAndColumn(x,y)
	local box = guiData.mainPanel.absSizes
	x, y = x-position.x, y-position.y
	local line = min(prevNumLines, floor((box.y.max-y)/fontSize) + 1)
	local column = min(numColumns, max(1, floor((x-box.x.min)/columnSize)))
	return line,column
end

local function columnBounds(index)
	local left = guiData.mainPanel.absSizes.x.min
	return left + (index == 1 and 0 or index*columnSize), left + (index+1)*columnSize
end

function widget:DrawScreen()
	if not guiData.mainPanel.visible or IsGUIHidden() then return end
	gl.PushMatrix()
	gl.Translate(position.x, position.y, 0)
	glCallList(backgroundDisplayList)
	-- Hover does not invalidate either cached display list.
	local x, y = GetMouseState()
	local hovered = self:IsAbove(x, y)
	local box = guiData.mainPanel.absSizes
	if hovered == "close" then
		local size = 42*widgetScale
		closeButton.Draw(box.x.max, box.y.max+size, size)
	elseif hovered == "mainPanel" then
		local line, column = getLineAndColumn(x,y)
		glColor(1, 1, 1, 0.08)
		if line <= 2 then
			local left,right = columnBounds(column)
			glRect(left, box.y.max-2*fontSize, right, box.y.max)
		else
			glRect(box.x.min, box.y.max-line*fontSize, box.x.max, box.y.max-(line-1)*fontSize)
		end
	end
	glColor(1, 1, 1, 1)
	glCallList(textDisplayList)
	gl.PopMatrix()
end

function ReGenerateBackgroundDisplayList()
	local box, s = guiData.mainPanel.absSizes, widgetScale
	gl.PushMatrix()
	gl.Scale(s, s, 1)
	ui.Dialog(box.x.min/s, box.y.min/s, box.x.max/s, box.y.max/s+42, "Stats")
	gl.PopMatrix()
	for i=3,prevNumLines do
		glColor(i%2 == 0 and evenLineColour or oddLineColour)
		glRect(box.x.min+1, box.y.max-i*fontSize+1, box.x.max-1, box.y.max-(i-1)*fontSize)
	end
	for index, name in ipairs(header) do
		if name == sortVar then
			local left,right = columnBounds(index)
			glColor(0.28, 0.25, 0.2, 1)
			glRect(left, box.y.max-2*fontSize, right, box.y.max-1)
			glColor(ui.accent)
			local top = sortAscending and box.y.max or box.y.max-2*fontSize+2
			glRect(left, top-2, right, top)
			break
		end
	end
	glColor(1, 1, 1, 1)
end

function ReGenerateTextDisplayList()
	local lineCount = 3
	local boxSizes = guiData.mainPanel.absSizes
	local baseYSize = boxSizes.y.max
	local size = min(fontSize*fontSizePercentage, (columnSize-4*widgetScale) / maxColumnTextSize)
	glBeginText()
		for col, headerName in ipairs(header) do
			local left,right = columnBounds(col)
			local caption = headerRemap[headerName]
			glText(caption[1], (left+right)/2, baseYSize-0.58*fontSize, size, "cv")
			glText(caption[2], (left+right)/2, baseYSize-1.42*fontSize, size, "cv")
		end
		if #teamData == 0 then
			glText("No team data yet", vsx/2, baseYSize-2.5*fontSize, size, "cv")
		end
		for _, allyTeamData in ipairs(teamData) do
			for _, teamData in ipairs(allyTeamData) do
				for column, varName in ipairs(header) do
					local value = teamData[varName]
					if value == huge or value == -huge then
						value = "-"
					elseif tonumber(value) then
						if varName:sub(1,5) ~= "units" and varName ~= "aggressionLevel" then
							value = convertSIPrefix(value,1,true,1)
						else
							value = convertSIPrefix(value)
						end
					end
					if value ~= "-" and (varName == "damageEfficiency" or varName == "killEfficiency") then
						value = value .. "%"
					end
					local color = ''
					if teamData.frame == "      "  then
						color = '\255\255\220\130'
					elseif lineCount % 2 == 1 then
						color = '\255\200\200\200'
					end
					local left,right = columnBounds(column)
					local label = color .. value
					local fitted = min(size, (right-left-5*widgetScale) / max(1, ui.Width(label, 1)))
					glText(label, (left+right)/2, baseYSize-(lineCount-0.5)*fontSize, fitted, "cv")
				end
				lineCount = lineCount + 1
			end
			lineCount = lineCount + 1 -- add line break after end of allyteam
		end
	glEndText()
end
