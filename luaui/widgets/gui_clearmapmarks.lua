function widget:GetInfo()
	return {
		name		= "Clearmapmarks button",
		desc		= "clears mapmarks, located next to advplayerlist",
		author		= "Floris",
		date		= "24 july 2016",
		license		= "GNU GPL, v2 or later",
		layer		= -3,			-- set to -5 to draw mascotte on top of advplayerlist
		enabled		= true
	}
end

local iconTexture = "LuaUI/Images/mapmarksfx/eraser.png"
local iconSize = 22

-- Follow the roster on a live HUD scale change. Resolve the anchor
-- after all widgets have received ViewResize, regardless of layer order.
widget.classicHUD = true
local icon, left, bottom, right, top
local elapsed, resized = 0, true

local function release()
	if not icon then return end
	gl.DeleteList(icon)
	icon = nil
	if WG.tooltip then WG.tooltip.RemoveTooltip("clearmapmarks") end
end

local function paint()
	gl.Texture(iconTexture)
	gl.TexRect(left, bottom, right, top)
	gl.Texture(false)
end

local function updatePosition()
	resized, elapsed = false, 0
	if not WG.advplayerlist_api then return release() end
	local p = WG.advplayerlist_api.GetPosition()
	local scale = p[5]
	local size = iconSize * scale
	local x = p[6] == false and p[4] + 5.3 * scale or p[2] - 5.3 * scale - size
	local y = math.max(0, p[3]) + 4 * scale
	if icon and x == left and y == bottom and x + size == right then return end
	release()
	left, bottom, right, top = x, y, x + size, y + size
	icon = gl.CreateList(paint)
	if WG.tooltip then
		WG.tooltip.AddTooltip("clearmapmarks", {left, bottom, right, top}, "Clear map marks and drawings")
	end
end

local function contains(x, y)
	return icon and x > left and x < right and y > bottom and y < top
end

function widget:Shutdown()
	release()
end

function widget:ViewResize()
	resized = true
end

function widget:Update(dt)
	elapsed = elapsed + dt
	if elapsed >= 1 then updatePosition() end
end

function widget:DrawScreen()
	if resized then updatePosition() end
	if not icon or Spring.IsGUIHidden() then return end
	if contains(Spring.GetMouseState()) then
		gl.Color(1, 1, 1, 1)
	else
		gl.Color(0.91, 0.94, 0.97, 0.91)
	end
	gl.CallList(icon)
	gl.Color(1, 1, 1, 1)
end

function widget:MousePress(mx, my, mb)
	if resized then updatePosition() end
	return mb == 1 and contains(mx, my)
end

function widget:MouseRelease(mx, my, mb)
	if mb == 1 and contains(mx, my) then Spring.SendCommands({"clearmapmarks"}) end
end
