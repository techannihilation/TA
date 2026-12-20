--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    gui_ally_res.lua
--  brief:   Shows your allies resources and allows quick resource transfer
--  author:  Owen Martindell
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "Ally Resource Bars (old)",
    desc      = "Shows your allies resources and allows quick resource transfer",
    author    = "Floris (org by: TheFatController)",
    date      = "25 april 2015",
    license   = "MIT/x11",
    layer     = -9, 
    enabled   = false  --  loaded by default?
  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local TOOL_TIPS = true
local showSelf	= true

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local GetTeamResources = Spring.GetTeamResources
local GetMyTeamID = Spring.GetMyTeamID
local GetMouseState = Spring.GetMouseState
local GetSpectatingState = Spring.GetSpectatingState
local IsReplay = Spring.IsReplay
local IsGUIHidden = Spring.IsGUIHidden
local ShareResources = Spring.ShareResources
local GetGameFrame = Spring.GetGameFrame
local GetTeamList = Spring.GetTeamList
local GetMyAllyTeamID = Spring.GetMyAllyTeamID
local mathMin = math.min
local gl, GL = gl, GL
local sF = string.format
local GetPlayerInfo = Spring.GetPlayerInfo

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local imageDirectory		= ":n:LuaUI/Images/allyres/"
local teamPic				= imageDirectory.."team.png"
local teamHighlightPic		= imageDirectory.."highlight.png"
local barBg					= imageDirectory.."barbg.png"
local bar					= imageDirectory.."bar.png"
local displayList
local staticList
local vsx, vsy = 0,0
local xPercentage      = 85
local yPercentage      = 85
local customScale = 1

local BAR_HEIGHT, BAR_SPACER, BAR_WIDTH, BAR_GAP
local TOTAL_BAR_HEIGHT, TOP_HEIGHT, BAR_OFFSET
local w, h, selfXoffset
local x1,y1
local dragX, dragY, previewX, previewY
local mx, my
local sentSomething = false
local enabled       = false
local transferring  = false
local transferTeam
local transferType
local teamList   = {}
local teamRes    = {}
local teamColors = {}
local teamIcons  = {}
local deadTeams  = {}
local sendEnergy = {}
local sendMetal  = {}
local trnsEnergy = {}
local trnsMetal  = {}
local labelText  = {}
local hoveredTeam
local sentEnergy = 0
local sentMetal  = 0
local gameFrame  = 0
local lastFrame  = -1
local myID

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local function getTeamNames()
  local teamNames = {}
  local playerList = Spring.GetPlayerList()
  for _,playerID in ipairs(playerList) do
    local name,_,spec,teamID = Spring.GetPlayerInfo(playerID)
    if not spec then
      if name and teamID then
        teamNames[teamID] = name
      end
    end
  end
  return teamNames
end

local function updateGuishader()
  if (WG['guishader_api'] ~= nil) then
	if not enabled then
		WG['guishader_api'].RemoveRect('allyres')
	else
		local x, y = previewX or x1, previewY or y1
		WG['guishader_api'].InsertRect(x, y, x+w, y+h, 'allyres')
	end
  end
end

function widget:Initialize()
  self:ViewResize(gl.GetViewSizes())
end

function widget:Shutdown()
    if (displayList) then gl.DeleteList(displayList) end
    if (staticList) then gl.DeleteList(staticList) end
    enabled = false
    updateGuishader()
end

local function layoutRows()
  dragX, dragY, previewX, previewY = nil, nil, nil, nil
  h = TOP_HEIGHT + #teamList * (TOTAL_BAR_HEIGHT + BAR_GAP)
  x1 = math.max(0, math.min(vsx - w, math.floor(vsx * xPercentage / 100 + 0.5)))
  y1 = math.max(0, math.min(vsy - h, math.floor(vsy * yPercentage / 100 + 0.5)))
  hoveredTeam, labelText[1], labelText[2] = nil, nil, nil
end

local function setUpTeam()
  teamList = {}
  teamRes = {}
  teamColors = {}
  myID = GetMyTeamID()
  local getTeams = GetTeamList(GetMyAllyTeamID())
  mx, my = 0,0
  local teamCount = 0
  for _,teamID in ipairs(getTeams) do
    if teamID ~= myID or showSelf then
      local eCur = GetTeamResources(teamID, "energy")
      if eCur and (not deadTeams[teamID]) then
        teamCount = teamCount + 1
        teamList[teamCount] = teamID
      end
    end
  end
  for key,teamID in ipairs(teamList) do
    local r,g,b = Spring.GetTeamColor(teamID)
    teamColors[teamID] = {r=r,g=g,b=b}
  end
  enabled = teamCount > (showSelf and 1 or 0)
  layoutRows()
  if transferTeam and (not enabled or deadTeams[transferTeam]) then
    transferring, transferTeam = false, nil
  end
  if not enabled then updateGuishader() end
  return enabled
end

local function updateStatics()
  if (staticList) then gl.DeleteList(staticList) end
  staticList = gl.CreateList( function()
	gl.PushMatrix()
    ui.Panel(x1, y1, x1 + w, y1 + h)
    local height = h - TOP_HEIGHT
    local teamNames = getTeamNames()
    teamIcons = {}
	for key,teamID in ipairs(teamList) do
	  if (teamID ~= myID or showSelf) then
		local _,active = GetPlayerInfo(teamID) 
		local xOffset = 0
		local opacityMultiplier = 1
		if showSelf then
			if (teamID == myID ) then 
				xOffset = xOffset + selfXoffset
			else
				xOffset = xOffset - selfXoffset
			end
		end
		local extraSize = 0
		if not active and gameFrame > 0 then
			extraSize = -math.min(3, BAR_HEIGHT)
		end
		gl.Color(teamColors[teamID].r,teamColors[teamID].g,teamColors[teamID].b,1*opacityMultiplier)
		gl.Texture(teamPic)
		gl.TexRect(x1+BAR_GAP+xOffset-extraSize, y1+height+extraSize, x1+TOP_HEIGHT+BAR_GAP+xOffset+extraSize, y1+height-TOTAL_BAR_HEIGHT-extraSize)
		gl.Texture(false)
		gl.Color(1,1,1,0.4*opacityMultiplier)
		gl.Texture(teamHighlightPic)
		gl.TexRect(x1+BAR_GAP+xOffset-extraSize, y1+height+extraSize, x1+TOP_HEIGHT+BAR_GAP+xOffset+extraSize, y1+height-TOTAL_BAR_HEIGHT-extraSize)
		gl.Texture(false)
		
		
		teamIcons[teamID] = 
		{
		 name = teamNames[teamID] or "No Player",
		 iy1 = y1+height+(BAR_GAP/2),
		 iy2 = y1+height-(BAR_GAP/2)-TOTAL_BAR_HEIGHT,
		}
		height = (height - TOTAL_BAR_HEIGHT - BAR_GAP)
	  end
	end
    gl.PopMatrix()
  end)
  updateGuishader()
end


-- Keep the display list until a resource change moves a visible pixel.
local function filledPixels(stock, storage)
  if storage <= 0 or stock <= 0 then return 0 end
  return mathMin(BAR_WIDTH, math.floor(BAR_WIDTH * stock / storage + 0.5))
end

local function updateBars()
  if (myID ~= GetMyTeamID()) then
    if setUpTeam() then
      updateStatics()
      updateBars()
    end
    return false 
  end
  local eCur, eMax, mCur, mMax
  local height = h - TOP_HEIGHT
  local changed = false
  for key,teamID in ipairs(teamList) do
    if (teamID ~= myID or showSelf) then
      eCur, eMax = GetTeamResources(teamID, "energy")
      mCur, mMax = GetTeamResources(teamID, "metal")
      eCur = eCur + (sendEnergy[teamID] or 0)
      mCur = mCur + (sendMetal[teamID] or 0)
      
		
      local xoffset = (x1+BAR_OFFSET)
	  local opacityMultiplier = 1
      if showSelf then
		if (teamID == myID ) then 
			xoffset = xoffset + selfXoffset
		else
			xoffset = xoffset - selfXoffset
		end
	  end
      local defs = teamRes[teamID]
      if not defs then
        defs = {}
        teamRes[teamID] = defs
      end
      local ex1 = xoffset
      local ey1 = y1+height
      local ex2 = xoffset+BAR_WIDTH
      local ex2b = xoffset + filledPixels(eCur, eMax)
      local ey2 = y1+height-BAR_HEIGHT
      local mx1 = xoffset
      local my1 = y1+height-BAR_HEIGHT-BAR_SPACER
      local mx2 = xoffset+BAR_WIDTH
      local mx2b = xoffset + filledPixels(mCur, mMax)
      local my2 = y1+height-TOTAL_BAR_HEIGHT
      local wasERec = defs.eRec
      local wasMRec = defs.mRec
      changed = changed or defs.ex1 ~= ex1 or defs.ey1 ~= ey1 or defs.ex2 ~= ex2 or defs.ex2b ~= ex2b or defs.ey2 ~= ey2 or defs.mx1 ~= mx1 or defs.my1 ~= my1 or defs.mx2 ~= mx2 or defs.mx2b ~= mx2b or defs.my2 ~= my2 or defs.om ~= opacityMultiplier
      defs.ex1 = ex1
      defs.ey1 = ey1
      defs.ex2 = ex2
      defs.ex2b = ex2b
      defs.ey2 = ey2
      defs.mx1 = mx1
      defs.my1 = my1
      defs.mx2 = mx2
      defs.mx2b = mx2b
      defs.my2 = my2
      defs.om = opacityMultiplier
      defs.eRec = nil
      defs.mRec = nil
      if (teamID == transferTeam) then
        if (transferType == "energy") then
          defs.eRec = true
        else
          defs.mRec = true
        end
      end
      changed = changed or wasERec ~= defs.eRec or wasMRec ~= defs.mRec
      height = (height - TOTAL_BAR_HEIGHT - BAR_GAP)
    end
  end
  if not changed and displayList then
    return false
  end
  if (displayList) then gl.DeleteList(displayList) end
  displayList = gl.CreateList( function()
	gl.PushMatrix()
    for _,d in pairs(teamRes) do
      if d.eRec then
        gl.Color(0.8, 0, 0, 0.8*d.om)
      else
        gl.Color(0.8, 0.8, 0, 0.13*d.om)
      end
		--gl.Rect(d.ex1,d.ey1,d.ex2,d.ey2)
		gl.Texture(barBg)
		gl.TexRect(d.ex1,d.ey1,d.ex2,d.ey2)
		gl.Texture(false)
        gl.Color(1, 1, 0, 1*d.om)
      --gl.Rect(d.ex1,d.ey1,d.ex2b,d.ey2) 
		gl.Texture(bar)
		gl.TexRect(d.ex1,d.ey1,d.ex2b,d.ey2)
		gl.Texture(false)
      if d.mRec then
        gl.Color(0.8, 0, 0, 0.8*d.om)
      else
        gl.Color(0.8, 0.8, 0.8, 0.13*d.om)
      end
      --gl.Rect(d.mx1,d.my1,d.mx2,d.my2)
		gl.Texture(barBg)
		gl.TexRect(d.mx1,d.my1,d.mx2,d.my2)
		gl.Texture(false)
      gl.Color(1, 1, 1, 1*d.om)
      --gl.Rect(d.mx1,d.my1,d.mx2b,d.my2)
		gl.Texture(bar)
		gl.TexRect(d.mx1,d.my1,d.mx2b,d.my2)
		gl.Texture(false)
    end
    gl.PopMatrix()
  end)
end

function widget:TeamDied(teamID)
  deadTeams[teamID] = true
  if setUpTeam() then
    updateStatics()
    updateBars()
  end
end

function widget:UnitCreated(unitID, unitDefID, unitTeam)
  if deadTeams[unitTeam] then
    deadTeams[unitTeam] = nil
    if setUpTeam() then
      updateStatics()
      updateBars()
    end
  end
end

local function transferResources(n)
  local sCur, sMax = GetTeamResources(transferTeam, transferType)
  local lCur, _, _, lInc, _, _, _, lRec = GetTeamResources(myID, transferType)
  if (transferType == "metal") then 
    lCur = (lCur - sentMetal)
    sCur = sCur + (sendMetal[transferTeam] or 0)
  else
    lCur = (lCur - sentEnergy)
    sCur = sCur + (sendEnergy[transferTeam] or 0)
  end
  local send = mathMin(mathMin((sMax-sCur),((lInc+lRec)*0.2)),lCur)
  if (send > 0) then
    if (transferType == "energy") then
      if sendEnergy[transferTeam] then
        sendEnergy[transferTeam] = (sendEnergy[transferTeam] + send)
      else
        sendEnergy[transferTeam] = send
        sentSomething = true
      end
      sentEnergy = (sentEnergy + send)
      trnsEnergy[transferTeam] = (send * 30)
    else
      if sendMetal[transferTeam] then
        sendMetal[transferTeam] = (sendMetal[transferTeam] + send)
      else
        sendMetal[transferTeam] = send
        sentSomething = true
      end
      sentMetal = (sentMetal + send)
      trnsMetal[transferTeam] = (send * 30)
    end
  end
end

function widget:GameFrame(n)
  gameFrame = n
  if n == 1 and setUpTeam() then
    updateStatics()
    updateBars()
  end
end

function widget:Update()
	
  if gameFrame ~= lastFrame then
    lastFrame = gameFrame
    if enabled then
	  updateBars()
	  if transferTeam then
	    transferResources(gameFrame)
	  end
	  if sentSomething and ((gameFrame % 16) == 0) then
	    for teamID,send in pairs(sendEnergy) do
		  ShareResources(teamID,"energy",send)
	    end
	    for teamID,send in pairs(sendMetal) do
	      ShareResources(teamID,"metal",send)
	    end
	    sendEnergy = {}
	    sendMetal = {}
	    trnsEnergy = {}
	    trnsMetal = {}
	    sentEnergy = 0
	    sentMetal = 0
	    sentSomething = false
	  end
	  if TOOL_TIPS then
	    local x, y = GetMouseState()
	    if (mx ~= x) or (my ~= y) or transferring or ((gameFrame % 15) == 0) then
		  mx = x
		  my = y
		  if (x > x1 + BAR_GAP) and (y > y1 + (BAR_GAP/2)) and (x < (x1 + w)) and (y < (y1 + h - TOP_HEIGHT) + (BAR_GAP/2)) then
		    local tooltipHandled = false
		    for teamID,defs in pairs(teamIcons) do
			  if (y < defs.iy1) and (y >= defs.iy2) then
			    tooltipHandled = true
			    if hoveredTeam ~= teamID or transferring or ((gameFrame % 15) == 0) then
			      hoveredTeam = teamID
			      local eCur, _, _, eInc, _, _, _, eRec = GetTeamResources(teamID, "energy")
			      local mCur, _, _, mInc, _, _, _, mRec = GetTeamResources(teamID, "metal")
			      eRec = eRec + (trnsEnergy[teamID] or 0)
			      mRec = mRec + (trnsMetal[teamID] or 0)      
			      labelText[1] = labelText[1] or {}
			      labelText[1].label = "\255\255\255\255"..defs.name
			      labelText[1].x = x1-BAR_GAP
			      labelText[1].y = defs.iy1-BAR_SPACER
			      labelText[1].size = TOTAL_BAR_HEIGHT*1.55
			      labelText[1].config = "orn"
			      labelText[2] = labelText[2] or {}
			      labelText[2].label = "\255\255\255\000E  + "..math.floor(sF("%.1f",eInc+eRec)).."\n\255\255\255\000      "..math.floor(sF("%.2f",eCur)).."\n\255\210\210\210M  + "..math.floor(sF("%.2f",mInc+mRec)).."\n\255\210\210\210     "..math.floor(sF("%.2f",mCur))
			      labelText[2].x = x1-BAR_GAP
			      labelText[2].y = defs.iy1-BAR_SPACER-(TOTAL_BAR_HEIGHT*1.5)
			      labelText[2].size = TOTAL_BAR_HEIGHT*1.4
			      labelText[2].config = "orn"
			    end
			    break
			  end
		    end
		    if not tooltipHandled then
		      hoveredTeam = nil
		      labelText[1] = nil
		      labelText[2] = nil
		    end
		  elseif (labelText) then
		    hoveredTeam = nil
		    labelText[1] = nil
		    labelText[2] = nil
		  end
	    end
	  end
    elseif myID ~= GetMyTeamID() and setUpTeam() then
	  updateStatics()
	  updateBars()
    end
  end
end


function widget:DrawScreen()
  if enabled and (not IsGUIHidden()) then
      if dragX then
        gl.PushMatrix()
        gl.Translate(previewX - x1, previewY - y1, 0)
      end
      gl.CallList(staticList)
      gl.CallList(displayList)
      if dragX then
        gl.PopMatrix()
      elseif labelText[1] then
        gl.PushMatrix()
        gl.Color(1, 1, 1, 0.8)
        gl.Text(labelText[1].label,labelText[1].x,labelText[1].y,labelText[1].size,labelText[1].config)
        gl.Color(0.8, 0.8, 0.8, 0.8)
        gl.Text(labelText[2].label,labelText[2].x,labelText[2].y,labelText[2].size,labelText[2].config)
        gl.PopMatrix()
      end
  else
	updateGuishader()
  end
end

-- Reuse the painted coordinates, including each team's horizontal offset.
-- A one-pixel bar must be reachable on both press and drag.
local function resourceAt(x, y, resource)
  for teamID, d in pairs(teamRes) do
    if teamID ~= myID and x >= d.ex1 and x < d.ex2 then
      if resource ~= "metal" and y >= d.ey2 and y < d.ey1 then
        return teamID, "energy"
      elseif resource ~= "energy" and y >= d.my2 and y < d.my1 then
        return teamID, "metal"
      end
    end
  end
end

function widget:MouseMove(x, y, dx, dy, button)
  if dragX then
    previewX = math.max(0, math.min(vsx - w, x - dragX))
    previewY = math.max(0, math.min(vsy - h, y - dragY))
    updateGuishader()
  elseif enabled and transferring and button == 1 then
    transferTeam = resourceAt(x, y, transferType)
  end
end

function widget:MousePress(x, y, button)
  if not self:IsAbove(x,y) then return false end
  if button == 2 and not transferring then
    dragX, dragY, previewX, previewY = x - x1, y - y1, x1, y1
    return true
  end
  if button ~= 1 or dragX or GetSpectatingState() or IsReplay() then return false end
  transferTeam, transferType = resourceAt(x, y)
  transferring = transferTeam ~= nil
  return transferring
end

function widget:MouseRelease(x, y, button)
  if button == 2 and dragX then
    xPercentage, yPercentage = previewX * 100 / vsx, previewY * 100 / vsy
    layoutRows()
    updateStatics()
    updateBars()
  end
  if button ~= 1 then return end
  transferring = false
  transferTeam = nil
end

function widget:IsAbove(mx, my)
  return enabled and not IsGUIHidden() and mx >= x1 and mx < x1+w and my >= y1 and my < y1+h
end

function widget:GetTooltip(mx, my)
	if widget:IsAbove(mx,my) then
		return "Your resource bars are offset to the left."
	end
end


local function processScaling()
  local size = (2.6 + vsx * vsy / 2330000 * customScale) * ui.ScaleFactor()
  BAR_HEIGHT = math.max(1, math.floor(size))
  BAR_SPACER = BAR_HEIGHT
  BAR_WIDTH = math.floor(14 * size)
  BAR_GAP = math.max(3, math.floor(3 * size))
  selfXoffset = -BAR_HEIGHT
  TOTAL_BAR_HEIGHT = BAR_SPACER + 2 * BAR_HEIGHT
  TOP_HEIGHT = BAR_GAP
  BAR_OFFSET = TOP_HEIGHT + BAR_SPACER + BAR_GAP
  w = BAR_WIDTH + BAR_OFFSET + BAR_GAP
  if myID ~= GetMyTeamID() then setUpTeam() else layoutRows() end
  if enabled then
    updateStatics()
    updateBars()
  end
end

function widget:ViewResize(viewSizeX, viewSizeY)
  vsx, vsy = viewSizeX, viewSizeY
  processScaling()
end

function widget:TextCommand(command)
    if (string.find(command, "allyresbars_sizeup") == 1  and  string.len(command) == 18) then 
		customScale = customScale + 0.2
		processScaling()
	end
    if (string.find(command, "allyresbars_sizedown") == 1  and  string.len(command) == 20) then 
		customScale = customScale - 0.2
		if customScale < 0.5 then 
			customScale = 0.5
		end
		processScaling()
	end
end

function widget:GetConfigData() --save config
  return {xPercentage=xPercentage, yPercentage=yPercentage, h=h, customScale=customScale}
end

function widget:SetConfigData(data) --load config
  if (data.xPercentage) and (data.yPercentage) and (data.h) then
    xPercentage = data.xPercentage
    yPercentage = data.yPercentage
    customScale = data.customScale or 1
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
