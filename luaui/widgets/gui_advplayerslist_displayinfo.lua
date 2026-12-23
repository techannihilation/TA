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
local left, right, bottom, top = 0, 0, 0, 0
local cache, timer, parentScale = {}, 0, 1
local clock, speed, fps
local labelGap = 0.4

local function metric(label, value, x, y, size)
	ui.Text(label, x, y, size, "xn", ui.muted)
	ui.Text(value, x + ui.Width(label, size) + labelGap * size, y, size, "xn", ui.text)
end

local function drawStatus()
	ui.Panel(left, bottom, right, top, "bottom")
	local width, y = right - left, (bottom + top) * 0.5
	gl.Color(0.82, 0.87, 0.90, 0.22)
	gl.Rect(left + 1, bottom, right - 1, bottom + 1)

	-- Give the three groups equal spacing, including on narrow spectator lists.
	local clockWidth = ui.Width("Clock" .. clock, 1) + labelGap
	local speedWidth = ui.Width("Speed" .. speed, 1) + labelGap
	local fpsWidth = ui.Width("FPS" .. (#fps < 3 and "000" or fps), 1) + labelGap
	local total = clockWidth + speedWidth + fpsWidth
	local size = math.min(ui.rosterTextSize * parentScale, width / (total + 2.4))
	local inset = (ui.rosterMargin + 2) * size / ui.rosterTextSize
	local gap = (width - 2 * inset - total * size) / 2
	local x = left + inset
	local speedX = x + clockWidth * size + gap
	local fpsX = speedX + speedWidth * size + gap
	local baseline = ui.TextBaseline(y, size)
	ui.BeginText()
	metric("Clock", clock, x, baseline, size)
	metric("Speed", speed, speedX, baseline, size)
	metric("FPS", fps, fpsX, baseline, size)
	ui.EndText()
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
		top = bottom + (16 + 2 * ui.rosterMargin) * parentScale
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
