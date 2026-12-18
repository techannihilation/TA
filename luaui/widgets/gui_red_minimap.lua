function widget:GetInfo()
	return {
	version   = "2",
	name      = "Red Minimap",
	desc      = "Requires Red UI Framework",
	author    = "Regret",
	date      = "December 7, 2009", --last change December 11,2009
	license   = "GNU GPL, v2 or later",
	layer     = 1,
	enabled   = true, --enabled by default
	handler   = true, --can use widgetHandler:x()
	}
end
local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local NeededFrameworkVersion = 8
local CanvasY = 734
local lastScale = 1
local function mapScale()
	return ui.Scale(Screen.vsx, Screen.vsy) * 576 / CanvasY
end
--1272,734 == 1280,768 windowed

local Config = {
	minimap = {
		px = 0,py = 0, --default start position
		sx = math.min(135*Game.mapX/Game.mapY,270),sy = 135, --background size
		
		bsx = 15,bsy = 15, --button size

		fadetime = 0.25, --fade effect time, in seconds
		fadedistance = 100, --distance from cursor at which console shows up when empty
		
		cresizebackground = {0.9,0.9,0.9,0.5}, --color {r,g,b,alpha}
		cresizecolor = {1,1,1,1},
		
		cmovebackground = {0,1,0,0.5},
		cmovecolor = {0.9,0.9,0.9,0.8},
		
		cborder = {0,0,0,1},
		
		dragbutton = {1}, --left mouse button
		tooltip = {
			--todo? kinda useless
		},
	},
}

local sformat = string.format
local sSendCommands = Spring.SendCommands
local sGetMiniMapGeometry = Spring.GetMiniMapGeometry
local sGetCameraState = Spring.GetCameraState

local glSlaveMiniMap = gl.SlaveMiniMap
local glResetState = gl.ResetState
local glResetMatrices = gl.ResetMatrices
local glDrawMiniMap = gl.DrawMiniMap

local function IncludeRedUIFrameworkFunctions()
	New = WG.Red.New(widget)
	Copy = WG.Red.Copytable
	SetTooltip = WG.Red.SetTooltip
	GetSetTooltip = WG.Red.GetSetTooltip
	Screen = WG.Red.Screen
end

local function RedUIchecks()
	local color = "\255\255\255\1"
	local passed = true
	if (type(WG.Red)~="table") then
		Spring.Echo(color..widget:GetInfo().name.." requires Red UI Framework.")
		passed = false
	elseif (type(WG.Red.Screen)~="table") then
		Spring.Echo(color..widget:GetInfo().name..">> strange error.")
		passed = false
	elseif (WG.Red.Version < NeededFrameworkVersion) then
		Spring.Echo(color..widget:GetInfo().name..">> update your Red UI Framework.")
		passed = false
	end
	if (not passed) then
		widgetHandler:ToggleWidget(widget:GetInfo().name)
		return false
	end
	IncludeRedUIFrameworkFunctions()
	return true
end

local rMinimap, moveHandle, resizeHandle

local function AutoResizeObjects()
	-- Scale the panel once, then place both handles from the same corner.
	-- Keep the handles on screen even after shrinking the window.
	local scale = mapScale()
	local ratio = scale / lastScale
	lastScale = scale
	local bw, bh = Config.minimap.bsx * scale, Config.minimap.bsy * scale
	local panel = rMinimap
	panel.sx = math.min(Screen.vsx, math.max(2 * bw, panel.sx * ratio))
	panel.sy = math.min(Screen.vsy - bh, math.max(bh + 1, panel.sy * ratio))
	panel.px = math.max(0, math.min(panel.px * ratio, Screen.vsx - panel.sx))
	panel.py = math.max(0, math.min(panel.py * ratio, Screen.vsy - panel.sy - bh))
	resizeHandle.sx, resizeHandle.sy = bw, bh
	moveHandle.sx, moveHandle.sy = bw, bh
	resizeHandle.px = panel.px + panel.sx - bw
	resizeHandle.py = panel.py + panel.sy - 1
	moveHandle.px, moveHandle.py = resizeHandle.px - bw, resizeHandle.py
end

local function createminimap(r)
	local minimap = {"rectangle",
		px=r.px,py=r.py,
		sx=r.sx,sy=r.sy,
		-- DrawScreen already paints the whole minimap frame. Keep the
		-- Red object for pointer events and the movable handles only.
		draw=false,
		obeyscreenedge = true,
	}
	
	local resizebutton = {"rectangle",
		px=r.px+r.sx-r.bsx,py=r.py+r.sy-1,
		sx=r.bsx,sy=r.bsy,
		
		color=r.cresizebackground,
		texturecolor=r.cmovecolor,
		texture="LuaUI/Images/RedMinimap/resize.png",		
		border=r.cborder,
		movable=r.dragbutton,
		overridecursor = true,
		overrideclick = r.dragbutton,
		
		effects = {
			fadein_at_activation = r.fadetime,
			fadeout_at_deactivation = r.fadetime,
		},
	}
	
	local movebutton = {"rectangle",
		px=r.px+r.sx-r.bsx*2+1,py=r.py+r.sy-1,
		sx=r.bsx,sy=r.bsy,
		
		color=r.cmovebackground,
		texturecolor=r.cmovecolor,
		texture="LuaUI/Images/RedMinimap/move.png",
		
		border=r.cborder,
		movable=r.dragbutton,
		obeyscreenedge = true,
		overridecursor = true,
		overrideclick = r.dragbutton,
		
		effects = {
			fadein_at_activation = r.fadetime,
			fadeout_at_deactivation = r.fadetime,
		},
	}
	
	widget.RedUIIdle = function(x, y)
		-- Include both handles below the map so a direct entry wakes them.
		return movebutton.active == false and resizebutton.active == false
			and movebutton.wasActive == false and resizebutton.wasActive == false
			and not movebutton.fadeStart and not resizebutton.fadeStart
			and not movebutton.wasclicked and not resizebutton.wasclicked
			and (x < minimap.px or y < minimap.py or x > resizebutton.px + resizebutton.sx
				or y > resizebutton.py + resizebutton.sy)
	end

	New(movebutton)
	New(resizebutton)
	New(minimap)
	
	resizebutton.mouseover = function(mx,my,self)
		self.active = nil
		movebutton.active = nil
		
		if (not self._mouseover) then
			self._color4 = self.color[4]
			self.color[4] = 4
		end
		
		self._mouseover = true
	end
	resizebutton.mousenotover = function(mx,my,self)
		if not self.wasclicked and not minimap._mouseover and not movebutton._mouseover then
			self.active = false --deactivate
		end
		
		if (self._mouseover) then
			self.color[4] = self._color4
		end
		
		self._mouseover = nil
	end
	
	movebutton.mouseover = function(mx,my,self)
		self.active = nil
		resizebutton.active = nil
		
		if (not self._mouseover) then
			self._color4 = self.color[4]
			self.color[4] = 1
		end
		
		self._mouseover = true
	end
	movebutton.mousenotover = function(mx,my,self)
		if not self.wasclicked and not minimap._mouseover and not resizebutton._mouseover then
			self.active = false --deactivate
		end
		
		if (self._mouseover) then
			self.color[4] = self._color4
		end
		
		self._mouseover = nil
	end
	
	minimap.onupdate=function(self)
		self.sx = resizebutton.px-self.px+resizebutton.sx
		self.sy = resizebutton.py-self.py+1

		-- Entering the handles directly from below must also wake them.
		local mouse = WG.Red.Mouse
		if mouse.y >= resizebutton.py and mouse.y <= resizebutton.py + resizebutton.sy
				and mouse.x >= movebutton.px and mouse.x <= resizebutton.px + resizebutton.sx then
			movebutton.active, resizebutton.active = nil, nil
		end
	end
	resizebutton.onupdate=function(self)
		-- Moving both handles together must not enforce the resize minimum.
		self.minpx = self.wasclicked and minimap.px + movebutton.sx or 0
		self.minpy = self.wasclicked and minimap.py + self.sy or 0
		self.maxpx = Screen.vsx
		self.maxpy = Screen.vsy
	end
	
	minimap.mousenotover = function(mx,my,self)
		self._mouseover = nil
	end
	
	minimap.mouseover = function(mx,my,self)
		self._mouseover = true
	
		movebutton.active = nil
		resizebutton.active = nil
	end
	
	minimap.movableslaves = {
		movebutton,
	}
	movebutton.movableslaves = {
		minimap,resizebutton,
	}
	resizebutton.movableslaves = {
		movebutton,
	}
	
	return minimap, movebutton, resizebutton
end

function widget:Initialize()
	oldMinimapGeometry = Spring.GetConfigString("MiniMapGeometry","2 2 200 200") -- store original geometry

	PassedStartupCheck = RedUIchecks()
	if (not PassedStartupCheck) then return end
	
	rMinimap, moveHandle, resizeHandle = createminimap(Config.minimap)
	WG.redMinimapActive = true
	
	glSlaveMiniMap(true)
	
	AutoResizeObjects() --fix for displacement on crash issue
end

local lastX, lastY, lastWidth, lastHeight
local frameList, frameDirty = nil, true
function widget:ViewResize(vsx, vsy)
	frameDirty = true
	lastX = nil -- the engine may reset its geometry on a window resize
	if PassedStartupCheck then
		Screen.vsx, Screen.vsy = vsx, vsy
		AutoResizeObjects()
	end
end

local stateCheckFrame = 0

function widget:Update()
	stateCheckFrame = stateCheckFrame + 1
	if stateCheckFrame >= 5 then
		stateCheckFrame = 0
		local _, _, _, _, minimized, maximized = sGetMiniMapGeometry()
		if minimized or maximized then
			glSlaveMiniMap(false)
			glSlaveMiniMap(true)
		end
		if minimized or sGetCameraState(false) == "ov" then
			rMinimap.active = false
		else
			rMinimap.active = nil
		end
	end

	local x, y, w, h = rMinimap.px, rMinimap.py, rMinimap.sx, rMinimap.sy
	if x == lastX and y == lastY and w == lastWidth and h == lastHeight then return end
	lastX, lastY, lastWidth, lastHeight = x, y, w, h
	frameDirty = true
	local pad = math.max(1, math.floor(3 * lastScale))
	sSendCommands(sformat("minimap geometry %i %i %i %i",
		x + pad + 0.5, y + pad + 0.5,
		math.max(1, w - 2*pad) + 0.5, math.max(1, h - 2*pad) + 0.5))
end

function widget:DrawScreen()
	if (rMinimap.active ~= nil) then
		return
	end
	-- Start with clean screen state. Recoil restores the matrices and
	-- blending around its cached minimap draw.
	glResetState()
	glResetMatrices()
	
	if frameDirty then
		local x, y = rMinimap.px, Screen.vsy - rMinimap.py
		if frameList then gl.DeleteList(frameList) end
		frameList = gl.CreateList(ui.Panel, x, y - rMinimap.sy, x + rMinimap.sx, y)
		frameDirty = false
	end
	gl.CallList(frameList)
	glDrawMiniMap()
end

function widget:Shutdown()
	WG.redMinimapActive = nil
	if frameList then gl.DeleteList(frameList) end
	glSlaveMiniMap(false)
	sSendCommands("minimap geometry "..oldMinimapGeometry)
end


--save/load stuff
--currently only position
function widget:GetConfigData() --save config
	if (PassedStartupCheck) then
		local vsy = Screen.vsy
		local unscale = 1 / lastScale --needed due to autoresize, stores unresized variables
		Config.minimap.px = rMinimap.px * unscale
		Config.minimap.py = rMinimap.py * unscale
		return {Config=Config}
	end
end
function widget:SetConfigData(data) --load config
	if (data.Config ~= nil) then
		Config.minimap.px = data.Config.minimap.px
		Config.minimap.py = data.Config.minimap.py
	end
end
