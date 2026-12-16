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
	GetWidgetObjects = WG.Red.GetWidgetObjects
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

local function AutoResizeObjects() --autoresize v2
	local vsx, vsy = Screen.vsx, Screen.vsy
	local newScale = mapScale()
	if newScale ~= lastScale then
		local lx = LastAutoResizeX or 1272
		local objects = GetWidgetObjects(widget)
		local scale = newScale / lastScale
		for i=1,#objects do
			local o = objects[i]
			local adjust = 0
			if ((o.movableslaves) and (#o.movableslaves > 0)) then
				adjust = (o.px*scale+o.sx*scale)-vsx
				if (((o.px+o.sx)-lx) == 0) then
					o._moveduetoresize = true
				end
			end
			if (o.px) then o.px = o.px * scale end
			if (o.py) then o.py = o.py * scale end
			if (o.sx) then o.sx = o.sx * scale end
			if (o.sy) then o.sy = o.sy * scale end
			if (o.fontsize) then o.fontsize = o.fontsize * scale end
			if (adjust > 0) then
				o._moveduetoresize = true
				o.px = o.px - adjust
				for j=1,#o.movableslaves do
					local s = o.movableslaves[j]
					s.px = s.px - adjust/scale
				end
			elseif ((adjust < 0) and o._moveduetoresize) then
				o._moveduetoresize = nil
				o.px = o.px - adjust
				for j=1,#o.movableslaves do
					local s = o.movableslaves[j]
					s.px = s.px - adjust/scale
				end
			end
		end
		LastAutoResizeX, lastScale = vsx, newScale
	end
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
		if ((not minimap._mouseover) and (not movebutton._mouseover)) then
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
		if ((not minimap._mouseover) and (not resizebutton._mouseover)) then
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
	end
	resizebutton.onupdate=function(self)
		if (self._mouseover) then
			self.minpx = minimap.px+r.bsx-1
			self.minpy = minimap.py+r.bsx
		else
			self.minpx = 0
			self.minpy = 0
		end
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
	
	return minimap
end

function widget:Initialize()
	oldMinimapGeometry = Spring.GetConfigString("MiniMapGeometry","2 2 200 200") -- store original geometry

	PassedStartupCheck = RedUIchecks()
	if (not PassedStartupCheck) then return end
	
	rMinimap = createminimap(Config.minimap)
	
	glSlaveMiniMap(true)
	
	AutoResizeObjects() --fix for displacement on crash issue
end

local frameList, frameDirty = nil, true
function widget:ViewResize(vsx, vsy)
	frameDirty = true
	if PassedStartupCheck then
		Screen.vsx, Screen.vsy = vsx, vsy
		AutoResizeObjects()
	end
end

local lastPos = {}
local lastResizeX, lastResizeY
local stateCheckFrame = 0
local stateCheckRate = 5

function widget:Update()
	stateCheckFrame = stateCheckFrame + 1
	if stateCheckFrame >= stateCheckRate then
		stateCheckFrame = 0

		local _,_,_,_,minimized,maximized = sGetMiniMapGeometry()
		if (maximized) then
			--hack to reset state minimap
			glSlaveMiniMap(false) 
			glSlaveMiniMap(true)
			----
		end
		
		if (minimized) then
			rMinimap.active = false
			--hack to reset state minimap
			glSlaveMiniMap(false) 
			glSlaveMiniMap(true)
			----
		else
			rMinimap.active = nil
		end
		
		local st = sGetCameraState()
		if (st.name == "ov") then --overview camera
			rMinimap.active = false
		elseif not minimized then
			rMinimap.active = nil
		end
	end

	if lastResizeX ~= Screen.vsx or lastResizeY ~= Screen.vsy then
		AutoResizeObjects()
		lastResizeX = Screen.vsx
		lastResizeY = Screen.vsy
	end

	local pad = math.max(1, math.floor(3 * lastScale))
	local px = rMinimap.px + pad + 0.5
	local py = rMinimap.py + pad + 0.5
	local sx = math.max(1, rMinimap.sx - 2*pad) + 0.5
	local sy = math.max(1, rMinimap.sy - 2*pad) + 0.5
	if ((lastPos.px ~= px) or (lastPos.py ~= py) or (lastPos.sx ~= sx) or (lastPos.sy ~= sy)) then
		frameDirty = true
		sSendCommands(sformat("minimap geometry %i %i %i %i",
		px,
		py,
		sx,
		sy))
	end
	lastPos.px = px
	lastPos.py = py
	lastPos.sx = sx
	lastPos.sy = sy
end

function widget:DrawScreen()
	if (rMinimap.active ~= nil) then
		return
	end
	-- this makes jK rage
	glResetState()
	glResetMatrices()
	----
	
	if frameDirty then
		local x, y = rMinimap.px, Screen.vsy - rMinimap.py
		if frameList then gl.DeleteList(frameList) end
		frameList = gl.CreateList(ui.Panel, x, y - rMinimap.sy, x + rMinimap.sx, y)
		frameDirty = false
	end
	gl.CallList(frameList)
	glDrawMiniMap()
	
	-- this makes jK rage
	glResetState()
	glResetMatrices()
	----
end

function widget:Shutdown()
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
