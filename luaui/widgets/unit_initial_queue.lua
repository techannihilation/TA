function widget:GetInfo()
	-- Puts it above minimap_startboxes with layer 0
	return {
		name = "Initial Queue",
		desc = "Allows you to queue buildings before game start",
		author = "Niobium",
		version = "1.6",
		date = "7 April 2010",
		license = "GNU GPL, v2 or later",
		layer = -1,
		enabled = true,
		handler = true
	}
end

-- 12 jun 2012: "uDef.isMetalExtractor" was replaced by "uDef.extractsMetal > 0" to fix "metal" mode map switching (by [teh]decay, thx to vbs and Beherith)
-- 20 march 2013: added keyboard support with BA keybinds (Bluestone)
-- august 2013: send queue length to cmd_idle_players (BrainDamage)
-- june 2015: guishader + rounded corners + hover effect + widget scales with resolution + remembers queue after /luaui reload (Floris)
-- 26 october 2021: v1.7: Simplify faction change ([MOL]Silver)
------------------------------------------------------------
-- Config
------------------------------------------------------------

-- Building ids
local COMMANDER = {
[UnitDefNames["armcom"].id] = "ARM",
[UnitDefNames["corcom"].id] = "CORE",
[UnitDefNames["tllcom"].id] = "TLL",
[UnitDefNames["talon_com"].id] = "TALON",
[UnitDefNames["gok_com"].id] = "GOK",
[UnitDefNames["rumad_com"].id] = "RUMAD",
}

local CONVERT_TABLE = {
[1] =  {[UnitDefNames["armsolar"].id] = "ARM", 		[UnitDefNames["corsolar"].id] = "CORE",		[UnitDefNames["tllsolar"].id] = "TLL", 		[UnitDefNames["talon_solar"].id] = "TALON", 		[UnitDefNames["gok_solar"].id] = "GOK",		[UnitDefNames["rumad_solar"].id] = "RUMAD", 		},
[2] =  {[UnitDefNames["armwin"].id] = "ARM", 		[UnitDefNames["corwin"].id] = "CORE",		[UnitDefNames["tllwin"].id] = "TLL", 		[UnitDefNames["talon_win"].id] = "TALON", 			[UnitDefNames["gok_win"].id] = "GOK",		[UnitDefNames["rumad_win"].id] = "RUMAD", 			},
[3] =  {[UnitDefNames["armgeo_mini"].id] = "ARM",	[UnitDefNames["corgeo_mini"].id] = "CORE", 	[UnitDefNames["tllgeo_mini"].id] = "TLL",	[UnitDefNames["talon_geo_mini"].id] = "TALON", 		[UnitDefNames["gok_geo_mini"].id] = "GOK",	[UnitDefNames["rumad_geo_mini"].id] = "RUMAD",		},
[4] =  {[UnitDefNames["armmstor"].id] = "ARM", 		[UnitDefNames["cormstor"].id] = "CORE", 	[UnitDefNames["tllmstor"].id] = "TLL",		[UnitDefNames["talon_mstor"].id] = "TALON", 		[UnitDefNames["gok_mstor"].id] = "GOK",		[UnitDefNames["rumad_mstor"].id] = "RUMAD", 		},
[5] =  {[UnitDefNames["armestor"].id] = "ARM", 		[UnitDefNames["corestor"].id] = "CORE", 	[UnitDefNames["tllestor"].id] = "TLL",		[UnitDefNames["talon_estor"].id] = "TALON", 		[UnitDefNames["gok_estor"].id] = "GOK",		[UnitDefNames["rumad_estor"].id] = "RUMAD", 		},
[6] =  {[UnitDefNames["armmex"].id] = "ARM", 		[UnitDefNames["cormex"].id] = "CORE",		[UnitDefNames["tllmex"].id] = "TLL", 		[UnitDefNames["talon_mex"].id] = "TALON", 			[UnitDefNames["gok_mex"].id] = "GOK",		[UnitDefNames["rumad_mex"].id] = "RUMAD", 			},
[7] =  {[UnitDefNames["armmakr"].id] = "ARM", 		[UnitDefNames["cormakr"].id] = "CORE", 		[UnitDefNames["tllmm"].id] = "TLL", 		[UnitDefNames["talon_makr"].id] = "TALON", 			[UnitDefNames["gok_makr"].id] = "GOK",		[UnitDefNames["rumad_metalmakerlvl1"].id] = "RUMAD", 			},
[8] =  {[UnitDefNames["armlab"].id] = "ARM", 		[UnitDefNames["corlab"].id] = "CORE", 		[UnitDefNames["tlllab"].id] = "TLL", 		[UnitDefNames["talon_clone_lab"].id] = "TALON", 	[UnitDefNames["gok_lab"].id] = "GOK",		--[[ [UnitDefNames["rumad_lab"].id] = "RUMAD", ]]	},
[9] =  {[UnitDefNames["armvp"].id] = "ARM", 		[UnitDefNames["corvp"].id] = "CORE", 		[UnitDefNames["tllvp"].id] = "TLL", 		[UnitDefNames["talon_vp"].id] = "TALON", 			[UnitDefNames["gok_lab"].id] = "GOK",		[UnitDefNames["rumad_vp"].id] = "RUMAD", 			},
[10] = {[UnitDefNames["armap"].id] = "ARM", 		[UnitDefNames["corap"].id] = "CORE", 		[UnitDefNames["tllap"].id] = "TLL",  		[UnitDefNames["talon_ap"].id] = "TALON", 			[UnitDefNames["gok_ap"].id] = "GOK",		[UnitDefNames["rumad_ap"].id] = "RUMAD", 			},
[11] = {[UnitDefNames["armeyes"].id] = "ARM", 		[UnitDefNames["coreyes"].id] = "CORE", 		[UnitDefNames["tlltower"].id] = "TLL",		[UnitDefNames["talon_eye"].id] = "TALON", 			[UnitDefNames["gok_eyes"].id] = "GOK",		[UnitDefNames["rumad_eyes"].id] = "RUMAD", 			},
[12] = {[UnitDefNames["armrad"].id] = "ARM", 		[UnitDefNames["corrad"].id] = "CORE",		[UnitDefNames["tllradar"].id] = "TLL", 		[UnitDefNames["talon_rad"].id] = "TALON", 			[UnitDefNames["gok_rad"].id] = "GOK",		--[[ [UnitDefNames["rumad_rad"].id] = "RUMAD", ]] 	},
[13] = {[UnitDefNames["armdrag"].id] = "ARM", 		[UnitDefNames["cordrag"].id] = "CORE", 		[UnitDefNames["tlldt"].id] = "TLL",			[UnitDefNames["talon_drag"].id] = "TALON", 			[UnitDefNames["gok_drag"].id] = "GOK",		[UnitDefNames["rumad_drag"].id] = "RUMAD", 			},
[14] = {[UnitDefNames["armllt"].id] = "ARM", 		[UnitDefNames["corllt"].id] = "CORE",		[UnitDefNames["tllllt"].id] = "TLL", 		[UnitDefNames["talon_llt"].id] = "TALON", 			[UnitDefNames["gok_llt"].id] = "GOK",		[UnitDefNames["rumad_llt"].id] = "RUMAD", 			},
[15] = {[UnitDefNames["armdl"].id] = "ARM", 		[UnitDefNames["cordl"].id] = "CORE", 		[UnitDefNames["tllshoretorp"].id] = "TLL",  																								--[[ [UnitDefNames["rumad_dl"].id] = "RUMAD", ]]	},
[16] = {[UnitDefNames["armrl"].id] = "ARM", 		[UnitDefNames["corrl"].id] = "CORE",		[UnitDefNames["tlllmt"].id] = "TLL",  		[UnitDefNames["talon_rl"].id] = "TALON", 			[UnitDefNames["gok_rl"].id] = "GOK",		[UnitDefNames["rumad_rl"].id] = "RUMAD", 			},
[17] = {[UnitDefNames["armtide"].id] = "ARM", 		[UnitDefNames["cortide"].id] = "CORE",		[UnitDefNames["tlltide"].id] = "TLL", 		[UnitDefNames["talon_tide"].id] = "TALON", 			[UnitDefNames["gok_tide"].id] = "GOK",		[UnitDefNames["rumad_tide"].id] = "RUMAD", },
[18] = {[UnitDefNames["armfmkr"].id] = "ARM", 		[UnitDefNames["corfmkr"].id] = "CORE", 		[UnitDefNames["tllwmconv"].id] = "TLL",		[UnitDefNames["talon_fmkr"].id] = "TALON", 			[UnitDefNames["gok_fmkr"].id] = "GOK",		--[[ [UnitDefNames["rumad_fmkr"].id] = "RUMAD", ]] 	},
[19] = {[UnitDefNames["armsy"].id] = "ARM", 		[UnitDefNames["corsy"].id] = "CORE", 		[UnitDefNames["tllsy"].id] = "TLL", 		[UnitDefNames["talon_sy"].id] = "TALON", 			[UnitDefNames["gok_sy"].id] = "GOK",		--[[ [UnitDefNames["rumad_sy"].id] = "RUMAD", ]] 	},
[20] = {[UnitDefNames["armsonar"].id] = "ARM", 		[UnitDefNames["corsonar"].id] = "CORE", 	[UnitDefNames["tllsonar"].id] = "TLL", 		[UnitDefNames["talon_sonar"].id] = "TALON", 		[UnitDefNames["gok_sonar"].id] = "GOK",		--[[ [UnitDefNames["rumad_sonar"].id] = "RUMAD", ]] },
[21] = {[UnitDefNames["armfdrag"].id] = "ARM", 		[UnitDefNames["corfdrag"].id] = "CORE", 	[UnitDefNames["tlldtns"].id] = "TLL", 		[UnitDefNames["talon_fdrag"].id] = "TALON", 		[UnitDefNames["gok_fdrag"].id] = "GOK",		--[[ [UnitDefNames["rumad_fdrag"].id] = "RUMAD", ]] },
[22] = {[UnitDefNames["armtl"].id] = "ARM", 		[UnitDefNames["cortl"].id] = "CORE", 		[UnitDefNames["tlltorp"].id] = "TLL", 		[UnitDefNames["talon_tl"].id] = "TALON", 			[UnitDefNames["gok_tl"].id] = "GOK", 		--[[ [UnitDefNames["rumad_tl"].id] = "RUMAD", ]] 	},
[23] = {[UnitDefNames["armfllt"].id] = "ARM", 		[UnitDefNames["corfllt"].id] = "CORE", 		[UnitDefNames["tllfllt"].id] = "TLL",															[UnitDefNames["gok_fllt"].id] = "GOK",		--[[ [UnitDefNames["rumad_fllt"].id] = "RUMAD", ]] 	},
[24] = {[UnitDefNames["armfrt"].id] = "ARM", 		[UnitDefNames["corfrt"].id] = "CORE", 		[UnitDefNames["tlllmtns"].id] = "TLL",		[UnitDefNames["talon_frl"].id] = "TALON", 			[UnitDefNames["gok_frl"].id] = "GOK", 		--[[ [UnitDefNames["rumad_frt"].id] = "RUMAD", ]] 	},
}

-- Classic pregame palette
local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local metalIcon, energyIcon = "LuaUI/Images/metal.png", "LuaUI/Images/energy.png"
local columns = 5
local cache, cells, positions = {}, {}, {}
local dirty, oldIcons = true
local vsx, vsy = gl.GetViewSizes()
local left, bottom, width, height, pitch, pad, band, scale
local dragX, dragY
local floor, min, max = math.floor, math.min, math.max
local color, rect = gl.Color, gl.Rect

-- Colors
local buildDistanceColor = {0.3, 1.0, 0.3, 0.6}

local buildLinesColor = {0.3, 1.0, 0.3, 0.6}

local borderNormalColor = {0.3, 1.0, 0.3, 0.5}

local borderClashColor = {0.7, 0.3, 0.3, 1.0}

local borderValidColor = {0.0, 1.0, 0.0, 1.0}

local borderInvalidColor = {1.0, 0.0, 0.0, 1.0}

local buildingQueuedAlpha = 0.5
local metalColor = "\255\196\196\255" -- Light blue
local energyColor = "\255\255\255\128" -- Light yellow
local buildColor = "\255\128\255\128" -- Light green
local whiteColor = "\255\255\255\255" -- White
local sDefID, sDef, selDefID
local buildQueue, buildNameToID, hoverText = {}, {}, {}
local gameStarted, areDragging = false, false
local isMex, weaponRange = {}, {}
local myTeamID = Spring.GetMyTeamID()
local amNewbie = (Spring.GetTeamRulesParam(myTeamID, "isNewbie") == 1)
local options = Spring.GetModOptions()
local fogEnabled = options.mo_fogofwar
local lastResources

------------------------------------------------------------
-- Local functions
------------------------------------------------------------
local function TraceDefID(mx, my)
	if gameStarted or not width then return end
	local col = floor((mx - left - pad) / pitch)
	local row = floor((bottom + height - band - my) / pitch)
	if col < 0 or col >= columns or row < 0 then return end
	return cells[1 + row * columns + col]
end

local function GetBuildingDimensions(uDefID, facing)
	local bDef = UnitDefs[uDefID]

	if (facing % 2 == 1) then
		return 4 * bDef.zsize, 4 * bDef.xsize
	else
		return 4 * bDef.xsize, 4 * bDef.zsize
	end
end

local function CanPlan(defID, x, z, facing)
	return not fogEnabled or (WG.Fog and WG.Fog.CanBuild(defID, x, z, facing))
end

local function DrawRange(x, y, z, radius, segments)
	-- Before GameStart only the start rectangle can contain explored ground.
	-- A ground-following circle across its edge would trace hidden hills.
	if fogEnabled and (not WG.Fog or not WG.Fog.IsExplored(x-radius, z-radius)
		or not WG.Fog.IsExplored(x+radius, z+radius)) then return end
	gl.DrawGroundCircle(x, y, z, radius, segments)
end

local function DrawBuilding(buildData, borderColor, buildingAlpha, drawRanges)
	local bDefID, bx, by, bz, facing = buildData[1], buildData[2], buildData[3], buildData[4], buildData[5]
	local bw, bh = GetBuildingDimensions(bDefID, facing)
	gl.DepthTest(false)
	gl.Color(borderColor)

	gl.Shape(GL.LINE_LOOP, {
		{
			v = {bx - bw, by, bz - bh}
		},
		{
			v = {bx + bw, by, bz - bh}
		},
		{
			v = {bx + bw, by, bz + bh}
		},
		{
			v = {bx - bw, by, bz + bh}
		}
	})

	if drawRanges then
		if isMex[bDefID] then
			gl.Color(1.0, 0.3, 0.3, 0.7)
			DrawRange(bx, by, bz, Game.extractorRadius, 50)
		end

		local wRange = weaponRange[bDefID]

		if wRange then
			gl.Color(1.0, 0.3, 0.3, 0.7)
			DrawRange(bx, by, bz, wRange, 40)
		end
	end

	gl.DepthTest(GL.LEQUAL)
	gl.DepthMask(true)

	if buildingAlpha == 1 then
		gl.Lighting(true)
	end

	gl.Color(1.0, 1.0, 1.0, buildingAlpha)
	gl.PushMatrix()
	gl.Translate(bx, by, bz)
	gl.Rotate(90 * facing, 0, 1, 0)
	gl.UnitShape(bDefID, Spring.GetMyTeamID(), false, true, false)
	gl.PopMatrix()
	gl.Lighting(false)
	gl.DepthTest(false)
	gl.DepthMask(false)
end

local function DrawUnitDef(uDefID, uTeam, ux, uy, uz)
	gl.Color(1.0, 1.0, 1.0, 1.0)
	gl.DepthTest(GL.LEQUAL)
	gl.DepthMask(true)
	gl.Lighting(true)
	gl.PushMatrix()
	gl.Translate(ux, uy, uz)
	gl.UnitShape(uDefID, uTeam, false, true, false)
	gl.PopMatrix()
	gl.Lighting(false)
	gl.DepthTest(false)
	gl.DepthMask(false)
end

local function DoBuildingsClash(buildData1, buildData2)
	local w1, h1 = GetBuildingDimensions(buildData1[1], buildData1[5])
	local w2, h2 = GetBuildingDimensions(buildData2[1], buildData2[5])

	return math.abs(buildData1[2] - buildData2[2]) < w1 + w2 and math.abs(buildData1[4] - buildData2[4]) < h1 + h2
end

-- The best mex can cover more than one deposit. Retain the snapped offset
-- from the nearest deposit instead of requiring a match at its exact center.
local function AnchorBuild(build)
	local layout = WG.startResources
	local id, x, z, facing = build[1], build[2], build[4], build[5]
	local geo = UnitDefs[id].needGeo
	if not layout or not (geo or isMex[id]) then return end
	local dx, dz = GetBuildingDimensions(id, facing)
	local best, distance = nil, math.huge
	for _, spot in ipairs(geo and layout.geo or layout.metal) do
		local sx, sz = x - spot.x, z - spot.z
		local d = sx*sx + sz*sz
		local covers = geo and math.abs(sx) < dx-4 and math.abs(sz) < dz-4
		if not geo then covers = d < Game.extractorRadius^2 end
		if covers and d < distance then best, distance = spot, d end
	end
	if best and best.teamID == myTeamID then
		build.spotKey, build.offsetX, build.offsetZ = best.key, x - best.x, z - best.z
	end
end

local function RefreshPlan(final, timeout)
	local layout = WG.startResources
	if not final and lastResources == layout then return true end
	if final and not timeout and (not layout or not layout.ready) then
		for _, build in ipairs(buildQueue) do
			if build.spotKey then return false end
		end
	end
	lastResources = layout
	local assigned = {}
	if layout and (not final or layout.ready) then
		for _, list in ipairs({layout.metal, layout.geo}) do
			for _, spot in ipairs(list) do
				if spot.teamID == myTeamID then assigned[spot.key] = spot end
			end
		end
	end
	for _, build in ipairs(buildQueue) do
		local id, facing = build[1], build[5]
		local spot = assigned[build.spotKey]
		if spot then
			build[2], build[3], build[4] = Spring.Pos2BuildPos(id,
				spot.x + build.offsetX, 0, spot.z + build.offsetZ, facing)
		end
		build.missing = build.spotKey and not spot
		if build.spotKey or (final and fogEnabled) then
			build.invalid = build.missing or not CanPlan(id, build[2], build[4], facing)
				or Spring.TestBuildOrder(id, build[2], build[3], build[4], facing) == 0
		end
	end
	-- A moved extractor must not displace a planned factory or other fixed order.
	for i, build in ipairs(buildQueue) do
		if build.spotKey and not build.invalid then
			for j, other in ipairs(buildQueue) do
				if (not other.spotKey or j < i) and not other.invalid and DoBuildingsClash(build, other) then
					build.invalid = true
					break
				end
			end
		end
	end
	if final then
		for i = #buildQueue, 1, -1 do
			if buildQueue[i].invalid then
				Spring.Echo("Initial queue skipped an invalid site for " .. UnitDefs[buildQueue[i][1]].humanName)
				table.remove(buildQueue, i)
			end
		end
	end
	return true
end

local function SetSelDefID(defID)
	selDefID = defID
	WG.InitialQueueMexID = isMex[defID] and defID or nil
	local MetalWidget = widgetHandler.knownWidgets["Pre Start Metal View"] or {}

	if (isMex[selDefID] ~= nil) ~= (Spring.GetMapDrawMode() == "metal") and MetalWidget.active == false then
		Spring.SendCommands("ShowMetalMap")
	end
end

local function GetUnitCanCompleteQueue(uID)
	local uDefID = Spring.GetUnitDefID(uID)
	if uDefID == sDefID then return true end
	-- What can this unit build ?
	local uCanBuild = {}
	local uBuilds = UnitDefs[uDefID].buildOptions

	for i = 1, #uBuilds do
		uCanBuild[uBuilds[i]] = true
	end

	-- Can it build everything that was queued ?
	for i = 1, #buildQueue do
		if not uCanBuild[buildQueue[i][1]] then return false end
	end

	return true
end

local function GetQueueCosts()
	local mCost = 0
	local eCost = 0
	local bCost = 0

	for i = 1, #buildQueue do
		local uDef = UnitDefs[buildQueue[i][1]]
		mCost = mCost + uDef.metalCost
		eCost = eCost + uDef.energyCost
		bCost = bCost + uDef.buildTime
	end

	return mCost, eCost, bCost
end

------------------------------------------------------------
-- Initialize/shutdown
------------------------------------------------------------
local function Position()
	if dragX then
		left = max(0, min(vsx-width, floor(dragX*vsx + 0.5)))
		bottom = max(0, min(vsy-height, floor(dragY*vsy + 0.5)))
	else
		left = 0
		local x, y, _, _, minimized, maximized = Spring.GetMiniMapGeometry()
		local ceiling = vsy - 34*scale
		if x and x < width and not minimized and not maximized and y > vsy/2 then
			ceiling = min(ceiling, y - 6*scale)
		end
		bottom = floor(max(60*scale, min((vsy-height)/2, ceiling-height)))
	end
	if WG.guishader_api then
		WG.guishader_api.InsertRect(left, bottom, left+width, bottom+height, "initialqueue")
	end
end

function widget:ViewResize()
	if not sDef then return end
	vsx, vsy = gl.GetViewSizes()
	scale = ui.Scale(vsx, vsy)
	pitch = max(1, floor(34*scale + 0.5))
	pad, band = floor(4*scale+0.5), floor(20*scale+0.5)
	width = columns*pitch + 2*pad
	height = math.ceil(#cells/columns)*pitch + 2*band
	Position()
	dirty = true
end

local function InitializeFaction(id)
	lastResources = nil
	sDefID, sDef = id, UnitDefs[id]
	cells, positions, buildNameToID, hoverText = sDef.buildOptions, {}, {}, {}
	for i, defID in ipairs(cells) do
		local def = UnitDefs[defID]
		positions[defID] = i
		buildNameToID[def.name] = defID
		hoverText[defID] = "\255\215\255\215" .. def.humanName .. "\n\255\240\240\240" .. def.tooltip
		isMex[defID] = def.extractsMetal > 0 or nil
		if def.maxWeaponRange > 16 then weaponRange[defID] = def.maxWeaponRange end
	end
	if selDefID and not positions[selDefID] then SetSelDefID(nil) end

	-- Reprice the plan only on faction changes, before drawing or dispatch.
	local faction = COMMANDER[id]
	for _, build in ipairs(buildQueue) do
		local original = build[1]
		for _, row in ipairs(CONVERT_TABLE) do
			-- One factory can represent multiple production lines on another side.
			if row[original] then
				for target, side in pairs(row) do
					if side == faction then build[1] = target break end
				end
			end
		end
	end
	widget:ViewResize()
end

function widget:Initialize()
	if Game.startPosType == 1 or Spring.GetGameFrame() > 0 or amNewbie or Spring.GetSpectatingState() then
		widgetHandler:RemoveWidget(self)
		return
	end
	-- A pregame LuaUI reload can happen after the original lobby side changed.
	local start = UnitDefs[Spring.GetTeamRulesParam(myTeamID, "startUnit")]
	if not start then
		local _, _, _, _, side = Spring.GetTeamInfo(myTeamID)
		start = side and side ~= "" and UnitDefNames[Spring.GetSideData(side)]
	end
	if not start then
		widgetHandler:RemoveWidget(self)
		return
	end
	InitializeFaction(start.id)
	WG.faction_change = InitializeFaction
end

function widget:Shutdown()
	ui.Release(cache)
	if WG.guishader_api then WG.guishader_api.RemoveRect("initialqueue") end
	WG.faction_change = nil
	WG.InitialQueueMexID = nil
end

function widget:GetConfigData()
	if Spring.GetSpectatingState() then return end
	local data = {dragX = dragX, dragY = dragY}
	if #buildQueue > 0 and Spring.GetGameFrame() == 0 then
		local gameID = Spring.GetGameRulesParam("gameID")
		if gameID then
			data.buildQueue, data.gameID = buildQueue, gameID
		end
	end
	return data
end

function widget:SetConfigData(data)
	dragX, dragY = data.dragX, data.dragY
	if data.buildQueue and data.gameID and Spring.GetGameFrame() == 0
		and data.gameID == Spring.GetGameRulesParam("gameID") then
		buildQueue = data.buildQueue
		lastResources = nil
	end
	if sDef then self:ViewResize() end
end

local function CellOrigin(index)
	return pad + ((index-1)%columns)*pitch, height - band - math.ceil(index/columns)*pitch
end

local function SummaryValue(value, x, room, align, tint)
	local size = 11.5*scale
	ui.Text(value, x, band/2, min(size, room/ui.Width(value, 1)), align, tint)
end

local function DrawPanel()
	ui.Panel(0, 0, width, height)
	local inset = max(1, floor(scale * 0.6))
	for i, id in ipairs(cells) do
		local x, y = CellOrigin(i)
		ui.IconRect(ui.Icon(id), x+inset, y+inset, x+pitch-inset, y+pitch-inset)
	end
	local y = height-band/2
	color(ui.accent)
	rect(0, height-max(1, floor(scale)), 34*scale, height)
	ui.Text("INITIAL QUEUE", 2*pad, y, 11.5*scale, "v", ui.accent)
	ui.Text(tostring(#buildQueue), width-2*pad, y, 11.5*scale, "rv", ui.text)
	color(0.78, 0.83, 0.85, 0.24)
	rect(88*scale, floor(y), width-34*scale, floor(y)+1)
	if #buildQueue == 0 then
		ui.Text("Shift + click to queue buildings", width/2, band/2, 11*scale, "cv", ui.muted)
	else
		local metal, energy, work = GetQueueCosts()
		local size = 10*scale
		local x, y = 2*pad, (band-size)/2
		color(1, 1, 1, 1)
		ui.IconRect(metalIcon, x, y, x+size, y+size)
		ui.IconRect(energyIcon, x+54*scale, y, x+54*scale+size, y+size)
		SummaryValue(string.format("%d", metal), x+13*scale, 39*scale, "v")
		SummaryValue(string.format("%d", energy), x+67*scale, 45*scale, "v")
		SummaryValue(string.format("%.1f s", work/sDef.buildSpeed), width-x, 46*scale, "rv", ui.accent)
	end
	color(1, 1, 1, 1)
end

local function Highlight(id, active)
	local x, y = CellOrigin(positions[id])
	local line = max(1, floor(scale + 0.5))
	color(1, 0.84, 0.54, active and 0.20 or 0.11)
	rect(x, y, x+pitch, y+pitch)
	color(ui.accent)
	rect(x, y, x+pitch, y+line)
	rect(x, y+pitch-line, x+pitch, y+pitch)
	rect(x, y, x+line, y+pitch)
	rect(x+pitch-line, y, x+pitch, y+pitch)
	if active then rect(x+pitch*0.2, y, x+pitch*0.8, y+2*line) end
end

function widget:DrawScreen()
	if gameStarted or Spring.IsGUIHidden() then return end
	if dirty or oldIcons ~= WG.OtaIcons then
		-- Upload textures before recording the cached panel.
		for _, id in ipairs(cells) do gl.Texture(ui.Icon(id)) end
		gl.Texture(metalIcon)
		gl.Texture(energyIcon)
		gl.Texture(false)
		ui.Cache(cache, DrawPanel, 0, 0, width, height)
		dirty, oldIcons = false, WG.OtaIcons
	end
	gl.PushMatrix()
	gl.Translate(left, bottom, 0)
	ui.DrawCached(cache)
	local hover = TraceDefID(Spring.GetMouseState())
	if selDefID then Highlight(selDefID, true) end
	if hover and hover ~= selDefID then Highlight(hover, false) end
	gl.PopMatrix()
	color(1, 1, 1, 1)
	if hover and WG.tooltip then
		WG.tooltip.ShowTooltip("initialqueue", hoverText[hover])
	end
end

-- Resolve again on click: the cursor or the metal layout can change between draws.
local function BuildPosition(defID, pos)
	local facing = Spring.GetBuildFacing()
	local x, y, z = Spring.Pos2BuildPos(defID, pos[1], pos[2], pos[3], facing)
	if fogEnabled and (not WG.Fog or not WG.Fog.IsExplored(x, z) and not CanPlan(defID, x, z, facing)) then return end
	if isMex[defID] and WG.SnapMexPosition then
		local snapped = WG.SnapMexPosition(defID, x, z, facing)
		if snapped and CanPlan(defID, snapped[1], snapped[3], facing) then
			return snapped[1], snapped[2], snapped[3], facing
		end
	end
	if CanPlan(defID, x, z, facing) then return x, y, z, facing end
end

function widget:DrawWorld()
	--don"t draw anything once the game has started; after that engine can draw queues itself
	if gameStarted then return end
	RefreshPlan(false)
	-- Set up gl
	gl.LineWidth(1.49)
	-- We need data about currently selected building, for drawing clashes etc
	local selBuildData

	if selDefID then
		local mx, my = Spring.GetMouseState()
		local _, pos = Spring.TraceScreenRay(mx, my, true)

		if pos then
			local bx, by, bz, buildFacing = BuildPosition(selDefID, pos)
			if bx then selBuildData = {selDefID, bx, by, bz, buildFacing} end
		end
	end

	local myTeamID = Spring.GetMyTeamID()
	local sx, sy, sz = Spring.GetTeamStartPosition(myTeamID) -- Returns -100, -100, -100 when none chosen
	local startChosen = sx and sx ~= -100

	if startChosen then
		-- Correction for start positions in the air
		sy = Spring.GetGroundHeight(sx, sz)
		-- Draw the starting unit at start position
		sDefID = sDef.id
		DrawUnitDef(sDefID, myTeamID, sx, sy, sz)
		gl.Color(buildDistanceColor)
		DrawRange(sx, sy, sz, sDef.buildDistance, 40)
	end

	-- Draw all the buildings
	local queueLineVerts = startChosen and {
		{
			v = {sx, sy, sz}
		}
	} or {}

	for b = 1, #buildQueue do
		local buildData = buildQueue[b]

		if not buildData.missing and CanPlan(buildData[1], buildData[2], buildData[4], buildData[5]) then
			local clash = buildData.invalid or (selBuildData and DoBuildingsClash(selBuildData, buildData))
			DrawBuilding(buildData, clash and borderClashColor or borderNormalColor, buildingQueuedAlpha)
			queueLineVerts[#queueLineVerts + 1] = {
				v = {buildData[2], buildData[3], buildData[4]}
			}
		end
	end

	-- Draw queue lines
	gl.Color(buildLinesColor)
	gl.LineStipple("springdefault")
	gl.Shape(GL.LINE_STRIP, queueLineVerts)
	gl.LineStipple(false)

	-- Draw selected building
	if selBuildData then
		if Spring.TestBuildOrder(selDefID, selBuildData[2], selBuildData[3], selBuildData[4], selBuildData[5]) ~= 0 then
			DrawBuilding(selBuildData, borderValidColor, 1.0, true)
		else
			DrawBuilding(selBuildData, borderInvalidColor, 1.0, true)
		end
	end

	-- Reset gl
	gl.Color(1.0, 1.0, 1.0, 1.0)
	gl.LineWidth(1.0)
end

------------------------------------------------------------
-- Game start
------------------------------------------------------------
local comGate = options.mo_comgate

function widget:GameFrame(n)
	if not gameStarted then
		gameStarted = true
	end

	-- Don"t run if we are a spec
	local areSpec = Spring.GetSpectatingState()

	if areSpec then
		widgetHandler:RemoveWidget(self)

		return
	end

	-- Don"t run if we didn"t queue anything
	if (#buildQueue == 0) then
		widgetHandler:RemoveWidget(self)

		return
	end

	if (n < 2) then return end -- Give the unit frames 0 and 1 to spawn
	if not RefreshPlan(true, n >= 141) then return end
	if #buildQueue == 0 then
		widgetHandler:RemoveWidget(self)
		return
	end
	--inform gadget how long is our queue
	local _, _, work = GetQueueCosts()
	local buildTime = work / sDef.buildSpeed
	Spring.SendCommands("luarules initialQueueTime " .. buildTime)

	if (n == 142) then
		Spring.Echo("> Starting unit never spawned !")
		widgetHandler:RemoveWidget(self)

		return
	end

	if (not comGate or n >= 141) then
		local tasker
		-- Search for our starting unit
		local units = Spring.GetTeamUnits(Spring.GetMyTeamID())

		for u = 1, #units do
			local uID = units[u]

			if GetUnitCanCompleteQueue(uID) then
				tasker = uID
				if Spring.GetUnitRulesParam(uID, "startingOwner") == Spring.GetMyPlayerID() then break end --we found our com even if cooping, assigning queue to this particular unit
			end
		end

		if tasker then
			for b = 1, #buildQueue do
				local buildData = buildQueue[b]

				Spring.GiveOrderToUnit(tasker, -buildData[1], {buildData[2], buildData[3], buildData[4], buildData[5]}, {"shift"})
			end

			widgetHandler:RemoveWidget(self)
		end
	end
end

------------------------------------------------------------
-- Mouse
------------------------------------------------------------
function widget:IsAbove(mx, my)
	return not gameStarted and width and mx >= left and mx < left+width and my >= bottom and my < bottom+height
end

local tooltipFormat = "Build %s\n%s\n" .. metalColor .. "%d m " .. whiteColor .. "/ " .. energyColor .. "%d e " .. whiteColor .. "/ " .. buildColor .. "%.1f sec"

function widget:GetTooltip(mx, my)
	local bDefID = TraceDefID(mx, my)
	if not bDefID then return "Middle-drag to move the initial queue" end
	local bDef = UnitDefs[bDefID]

	return string.format(tooltipFormat, bDef.humanName, bDef.tooltip, bDef.metalCost, bDef.energyCost, bDef.buildTime / sDef.buildSpeed)
end

local function SetBuildFacing()
	local wx, wy, _, _ = Spring.GetScreenGeometry()
	local _, pos = Spring.TraceScreenRay(wx / 2, wy / 2, true)
	if not pos then return end
	local x = pos[1]
	local z = pos[3]
	local facing

	if math.abs(Game.mapSizeX - 2 * x) > math.abs(Game.mapSizeZ - 2 * z) then
		if (2 * x > Game.mapSizeX) then
			facing = 3
		else
			facing = 1
		end
	else
		if (2 * z > Game.mapSizeZ) then
			facing = 2
		else
			facing = 0
		end
	end

	Spring.SetBuildFacing(facing)
end

local needBuildFacing = true

function widget:MousePress(mx, my, mButton)
	if gameStarted then return false end
	if WG.IsAboveStartPanel and WG.IsAboveStartPanel(mx,my) then return false end
	local tracedDefID = TraceDefID(mx, my)

	if self:IsAbove(mx, my) then
		if mButton == 1 then
			if not tracedDefID then return true end
			if needBuildFacing then
				SetBuildFacing()
				needBuildFacing = false
			end

			SetSelDefID(tracedDefID)

			return true
		elseif mButton == 2 or mButton == 3 then
			areDragging = true

			return true
		end
	else
		if selDefID then
			if mButton == 1 then
				local _, pos = Spring.TraceScreenRay(mx, my, true)
				if not pos then return end
				RefreshPlan(false)
				local bx, by, bz, buildFacing = BuildPosition(selDefID, pos)
				if bx and Spring.TestBuildOrder(selDefID, bx, by, bz, buildFacing) ~= 0 then
					local buildData = {selDefID, bx, by, bz, buildFacing}
					AnchorBuild(buildData)

					local _, _, meta, shift = Spring.GetModKeyState()

					if meta then
						table.insert(buildQueue, 1, buildData)
					elseif shift then
						local anyClashes = false

						for i = #buildQueue, 1, -1 do
							if DoBuildingsClash(buildData, buildQueue[i]) then
								anyClashes = true
								table.remove(buildQueue, i)
							end
						end

						if not anyClashes then
							buildQueue[#buildQueue + 1] = buildData
						end
					else
						buildQueue = {buildData}
					end

					dirty = true
					if not shift then
						SetSelDefID(nil)
					end
				end

				return true
			elseif mButton == 3 then
				SetSelDefID(nil)

				return true
			end
		end
	end
end

function widget:MouseMove(mx, my, dx, dy)
	if areDragging then
		dragX, dragY = max(0, min(vsx-width, left+dx))/vsx, max(0, min(vsy-height, bottom+dy))/vsy
		Position()
	end
end

function widget:MouseRelease(mx, my, mButton)
	areDragging = false
	local tracedDefID = TraceDefID(mx, my)

	if tracedDefID then
		if mButton == 1 then
			if needBuildFacing then
				SetBuildFacing()
				needBuildFacing = false
			end

			SetSelDefID(tracedDefID)

			return true
		end
	end
end

------------------------------------------------------------
-- Misc
------------------------------------------------------------
function widget:TextCommand(cmd)
	-- Facing commands are only handled by spring if we have a building selected, which isn"t possible pre-game
	local m = cmd:match("^buildfacing (.+)$")

	if m then
		local oldFacing = Spring.GetBuildFacing()
		local newFacing

		if (m == "inc") then
			newFacing = (oldFacing + 1) % 4
		elseif (m == "dec") then
			newFacing = (oldFacing + 3) % 4
		else
			return false
		end

		Spring.SetBuildFacing(newFacing)

		Spring.Echo("Buildings set to face " .. ({"South", "East", "North", "West"})[1 + newFacing])

		return true
	end

	local buildName = cmd:match("^buildunit_([^%s]+)$")

	if buildName then
		local bDefID = buildNameToID[buildName]

		if bDefID then
			SetSelDefID(bDefID)

			return true
		end
	end
end
