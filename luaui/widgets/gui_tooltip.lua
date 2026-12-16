
function widget:GetInfo()
	return {
		name      = "Tooltip",
		desc      = "Shows detailed unit stats",
		author    = "Floris",
		date      = "April 2017",
		license   = "GNU GPL, v2 or later",
		layer     = -9999999999,
		enabled   = true,  --  loaded by default?
	}
end

------------------------------------------------------------------------------------
-- Info
------------------------------------------------------------------------------------
--[[

-- Availible API functions:
WG['tooltip'].AddTooltip(name, area, value, delay, x, y)  -- area: {x1,y1,x2,y2}   value: 'text'   delay(optional): #seconds   x/y(optional): display coordinates
WG['tooltip'].RemoveTooltip(name)

WG['tooltip'].ShowTooltip(name, value, x, y)    -- x/y (optional): display coordinates

You can use 'AddTooltip' to add a screen area that will display a tooltip when you hover over it

Use 'ShowTooltip' to directly show a tooltip, the name you give should be unique, and not one you desined in 'AddTooltip'
(the name will be deleted after use)

]]--
------------------------------------------------------------------------------------
-- Config
------------------------------------------------------------------------------------

local defaultDelay = 0.4
local usedFontSize = 13
local xOffset = 32
local yOffset = -32-usedFontSize

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local widgetScale

-- Speedups
------------------------------------------------------------------------------------

local glText = gl.Text
local glTranslate = gl.Translate

local spGetMouseState = Spring.GetMouseState

local vsx, vsy = Spring.GetViewGeometry()

local tooltips = {}

------------------------------------------------------------------------------------
-- Functions
------------------------------------------------------------------------------------

function widget:Initialize()
	init()
end

function widget:Shutdown()
    WG.tooltip = nil
	if (WG['guishader_api'] ~= nil) then
        for name, tooltip in pairs(tooltips) do
		    WG['guishader_api'].RemoveRect('tooltip_'..name)
        end
	end
end

function init()
	vsx, vsy = gl.GetViewSizes()
	widgetScale = ui.Scale(vsx, vsy)

    if WG['tooltip'] == nil then
        WG['tooltip'] = {}
        WG['tooltip'].AddTooltip = function(name, area, value, delay)
			if (value ~= nil and area and area[1]~=nil and area[2]~=nil and area[3]~=nil and area[4]~=nil) or tooltips[name] ~= nil and tooltips[name].value ~= nil then
                if delay == nil then delay = defaultDelay end
                tooltips[name] = {area=area, delay=delay}
                if value ~= nil then
                    tooltips[name].value = tostring(value)
                end
            end
        end
        WG['tooltip'].RemoveTooltip = function(name)
            if tooltips[name] ~= nil then
                tooltips[name] = nil
            end
        end
        WG['tooltip'].ShowTooltip = function(name, value, x, y)
            if value ~= nil then
                tooltips[name] = {value=tostring(value) }
                if x ~= nil and y ~= nil then
                    tooltips[name].pos = {x,y}
                end
            end
        end
    end
end


function widget:ViewResize(x,y)
	init()
end


function IsOnRect(x, y, BLcornerX, BLcornerY,TRcornerX,TRcornerY)
	return x >= BLcornerX and x <= TRcornerX and y >= BLcornerY and y <= TRcornerY
end


function lines(str)
  local t = {}
  local function helper(line) table.insert(t, line) return "" end
  helper((str:gsub("(.-)\r?\n", helper)))
  return t
end

function drawTooltip(name, x, y)
	--Spring.Echo('Showing tooltip:  '..name)

	local paddingH = 7 *widgetScale
	local paddingW = paddingH * 1.33
	local posX = x + paddingW
	local posY = y + paddingH
	
	local fontSize = usedFontSize*widgetScale*0.8
	local maxWidth = 0
	local maxHeight = 0
	local lineHeight = fontSize + (fontSize/4.5)
	local lines = lines(tooltips[name].value)
	
	-- get text dimentions
	for i, line in ipairs(lines) do
		maxWidth = math.max(maxWidth, (gl.GetTextWidth(line)*fontSize), maxWidth)
		maxHeight = maxHeight + lineHeight
	end
	-- adjust position when needed
	if posX+maxWidth+paddingW+paddingW > vsx then
		posX = posX - maxWidth - paddingW - paddingW - (xOffset*widgetScale)
	end
	if posX - paddingW < 0 then
		posX = 0 + paddingW
	end
	if posY + paddingH > vsy then
		posY = (posY - (posY - vsy)) - paddingH
	end
	if posY-maxHeight-paddingH-paddingH < 0 then
		posY = 0 + maxHeight + paddingH + paddingH
	end
	
	-- draw background
	ui.Panel(posX-paddingW, posY-maxHeight-paddingH, posX+maxWidth+paddingW, posY+paddingH)
	if (WG['guishader_api'] ~= nil) then
		WG['guishader_api'].InsertRect(posX-paddingW, posY-maxHeight-paddingH, posX+maxWidth+paddingW, posY+paddingH, 'tooltip_'..name)
	end
	
	-- draw text
	maxHeight = -fontSize*0.93
	glTranslate(posX, posY, 0)
	gl.BeginText()
	for i, line in ipairs(lines) do
		glText('\255\244\244\244'..line, 0, maxHeight, fontSize, "o")
		maxHeight = maxHeight - lineHeight
	end
	gl.EndText()
	glTranslate(-posX, -posY, 0)
end

local cleanupGuishaderAreas = {}

function widget:DrawScreen()
	if not next(tooltips) and not next(cleanupGuishaderAreas) then return end
	if Spring.IsGUIHidden() then return end
	local x, y = spGetMouseState()
	local now = os.clock()
	if (WG['guishader_api'] ~= nil) then
		for name, _ in pairs(cleanupGuishaderAreas) do
			WG['guishader_api'].RemoveRect(name)
			cleanupGuishaderAreas[name] = nil
		end
	end
	for name, tooltip in pairs(tooltips) do
		if tooltip.area == nil or (tooltip.area[4]~= nil and IsOnRect(x, y, tooltip.area[1], tooltip.area[2], tooltip.area[3], tooltip.area[4])) then
			if tooltip.area == nil then
                if tooltip.pos ~= nil then
				    drawTooltip(name, tooltip.pos[1], tooltip.pos[2])
                else
                    drawTooltip(name, x + (xOffset*widgetScale), y + (yOffset*widgetScale))
                end
				tooltips[name] = nil
				if WG.guishader_api then cleanupGuishaderAreas['tooltip_'..name] = true end
			else
				if tooltip.displayTime == nil then
					tooltip.displayTime = now + tooltip.delay
				elseif tooltip.displayTime <= now then
                    if tooltip.pos ~= nil then
                        drawTooltip(name, tooltip.pos[1], tooltip.pos[2])
                    else
                        drawTooltip(name, x + (xOffset*widgetScale), y + (yOffset*widgetScale))
                    end
				end
			end
		else
			if tooltip.displayTime ~= nil then
				tooltip.displayTime = nil
				if (WG['guishader_api'] ~= nil)  then
					WG['guishader_api'].RemoveRect('tooltip_'..name)
				end
			end
		end
	end
end

------------------------------------------------------------------------------------
