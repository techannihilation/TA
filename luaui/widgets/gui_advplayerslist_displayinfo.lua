--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--	file: gui_musicPlayer.lua
--	brief:	yay music
--	author:	cake
--
--	Copyright (C) 2007.
--	Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
	return {
		name	= "AdvPlayersList info",
		desc	= "Displays current gametime, fps and gamespeed",
		author	= "Floris",
		date	= "april 2017",
		license	= "GNU GPL, v2 or later",
		layer	= -4,
		enabled	= true,	--	loaded by default?
	}
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local left, right, bottom, top, scale = 0, 0, 0, 0, 1
local cache, timer, parentScale = {}, 0, 1
local clock, speed, fps

local function drawStatus()
	ui.Panel(left, bottom, right, top)
	local x, y = left + 10 * scale, (bottom + top) * 0.5
	local size = math.min(11.5 * scale, (right - left) / 17)
	gl.Color(ui.muted)
	gl.BeginEnd(GL.LINE_LOOP, function()
		for i = 0, 15 do
			local angle = i * math.pi / 8
			gl.Vertex(x + size * 0.44 * math.cos(angle), y + size * 0.44 * math.sin(angle))
		end
	end)
	gl.Rect(x - 0.5, y, x + 0.5, y + size * 0.33)
	gl.Rect(x, y - 0.5, x + size * 0.23, y + 0.5)
	gl.Color(ui.text)
	ui.Text(clock, x + size * 0.81, y, size, "v")
	ui.Text("Speed   " .. speed .. "x", (left + right) * 0.5, y, size, "cv")
	ui.Text("FPS   " .. fps, right - 8 * scale, y, size, "rv")
	gl.Color(1, 1, 1, 1)
end

local function refresh()
	local anchor = WG.music or WG.advplayerlist_api
	if not anchor or not anchor.GetPosition then
		if clock then
			ui.Release(cache)
			clock = nil
			if WG.guishader_api then WG.guishader_api.RemoveRect("displayinfo") end
		end
		return
	end
	local p = anchor.GetPosition()
	bottom, left, right, parentScale = p[1], p[2], p[4], p[5]
	scale = ui.Scale(gl.GetViewSizes())
	top = bottom + 21 * scale
	local _, gameSpeed = Spring.GetGameSpeed()
	local seconds = math.max(0, math.floor(Spring.GetGameSeconds()))
	clock = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
	speed, fps = string.format("%.2f", gameSpeed), Spring.GetFPS()
	cache.dirty = true
	if WG.guishader_api then WG.guishader_api.InsertRect(left, bottom, right, top, "displayinfo") end
end

function widget:Initialize()
	WG.displayinfo = {GetPosition = function() return {top, left, bottom, right, parentScale} end}
	Spring.SendCommands({"fps 0", "clock 0", "speed 0"})
	refresh()
end

function widget:Shutdown()
	if WG.guishader_api then WG.guishader_api.RemoveRect("displayinfo") end
	ui.Release(cache)
	WG.displayinfo = nil
end

function widget:Update(dt)
	timer = timer + dt
	if timer >= 0.5 then
		timer = 0
		refresh()
	end
end

function widget:ViewResize()
	timer = 1
end

function widget:DrawScreen()
	if not clock or Spring.IsGUIHidden() then return end
	if cache.dirty then
		local x, y = math.floor(left), math.floor(bottom)
		ui.Cache(cache, drawStatus, x, y, math.ceil(right) - x, math.ceil(top) - y)
		cache.dirty = false
	end
	ui.DrawCached(cache)
end
