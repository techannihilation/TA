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

local function metric(label, value, center, y, size)
	local gap = 0.4 * size
	local width = ui.Width(label, size) + gap + ui.Width(value, size)
	gl.Color(ui.muted)
	ui.Text(label, center - width / 2, y, size, "v")
	gl.Color(ui.text)
	ui.Text(value, center + width / 2, y, size, "rv")
end

local function drawStatus()
	ui.Panel(left, bottom, right, top, "bottom")
	local width, y = right - left, (bottom + top) * 0.5
	local a, b = left + 0.32 * width, right - 0.32 * width
	gl.Color(0.82, 0.87, 0.90, 0.22)
	gl.Rect(left + 1, bottom, right - 1, bottom + 1)
	gl.Rect(a, bottom + 1, a + 1, top - 1)
	gl.Rect(b, bottom + 1, b + 1, top - 1)
	-- Fit even when the roster has fewer columns in spectator mode.
	local size = math.min(11 * scale, (a - left) / (ui.Width(clock, 1) + 2.4),
		(b - a) / (ui.Width("Speed" .. speed, 1) + 1.4),
		(right - b) / (ui.Width("FPS" .. fps, 1) + 1.4))
	local x = (left + a - ui.Width(clock, size)) / 2 - size * 0.2
	gl.Color(ui.muted)
	gl.BeginEnd(GL.LINE_LOOP, function()
		for i = 0, 15 do
			local angle = i * math.pi / 8
			gl.Vertex(x + size * 0.44 * math.cos(angle), y + size * 0.44 * math.sin(angle))
		end
	end)
	gl.Rect(x - 0.5, y, x + 0.5, y + size * 0.33)
	gl.Rect(x, y - 0.5, x + size * 0.23, y + 0.5)
	gl.BeginText()
	gl.Color(ui.text)
	ui.Text(clock, x + size * 0.81, y, size, "v")
	metric("Speed", speed, (a + b) / 2, y, size)
	metric("FPS", fps, (b + right) / 2, y, size)
	gl.EndText()
	gl.Color(1, 1, 1, 1)
end

local function refresh()
	cache.resized = false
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
	local _, gameSpeed = Spring.GetGameSpeed()
	local seconds = math.max(0, math.floor(Spring.GetGameSeconds()))
	local currentFPS = Spring.GetFPS()
	local moved = bottom ~= p[1] or left ~= p[2] or right ~= p[4] or parentScale ~= p[5]
	if clock and not moved and not cache.dirty and cache.seconds == seconds
		and cache.gameSpeed == gameSpeed and cache.fps == currentFPS then return end
	bottom, left, right, parentScale = p[1], p[2], p[4], p[5]
	if moved or not clock or cache.dirty then
		scale = ui.Scale(gl.GetViewSizes())
		top = bottom + 18 * scale
		if WG.guishader_api then WG.guishader_api.InsertRect(left, bottom, right, top, "displayinfo") end
	end
	clock = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
	speed, fps = string.format("%.2fx", gameSpeed), tostring(currentFPS)
	cache.seconds, cache.gameSpeed, cache.fps = seconds, gameSpeed, currentFPS
	cache.dirty = true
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
	cache.dirty, cache.resized = true, true
end

function widget:DrawScreen()
	if cache.resized then refresh() end
	if not clock or Spring.IsGUIHidden() then return end
	if cache.dirty then
		local x, y = math.floor(left), math.floor(bottom)
		ui.Cache(cache, drawStatus, x, y, math.ceil(right) - x, math.ceil(top) - y)
		cache.dirty = false
	end
	ui.DrawCached(cache)
end
