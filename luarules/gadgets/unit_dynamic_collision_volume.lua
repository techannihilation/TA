function gadget:GetInfo()
	return {
		name    = "Dynamic collision volume & Hitsphere Scaledown",
		desc    = "Adjusts hit volumes during construction and deployment",
		author  = "Deadnight Warrior",
		date    = "Nov 26, 2011",
		license = "GNU GPL, v2 or later",
		layer   = 0,
		enabled = true,
	}
end

if not gadgetHandler:IsSyncedCode() then
	return false
end

local spGetUnitArmored = Spring.GetUnitArmored
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spSetUnitCollisionVolumeData = Spring.SetUnitCollisionVolumeData
local spSetUnitMidAndAimPos = Spring.SetUnitMidAndAimPos
local popups = include("LuaRules/Configs/CollisionVolumes.lua")
local fullVolumes = {}
local CYLINDER, BOX, SPHERE = 1, 2, 3
local Y_AXIS = 1
local FULL_SIZE_PROGRESS = 0.8
local UPDATE_PERIOD = 15

-- Spread the two checks per simulation second across frames.
local builds, deployed = {}, {}
for phase = 0, UPDATE_PERIOD - 1 do
	builds[phase] = {}
	deployed[phase] = {}
end

-- Cache each definition's full shape before any construction or armor changes.
local function fullVolume(unitID, unitDefID)
	local v = fullVolumes[unitDefID]
	if not v then
		v = {Spring.GetUnitCollisionVolumeData(unitID)}
		local x, y, z, ox, oy, oz = unpack(v, 1, 6)
		local states = popups[unitDefID]
		if states then
			states.open = v
			v.aimY = states.openAimY
		end
		-- Aim at the hull if the normal midpoint is outside its central half.
		if not v.aimY and (math.abs(ox) > x * 0.25 or math.abs(oy) > y * 0.25 or math.abs(oz) > z * 0.25) then
			-- Recoil uses -rightdir for collision transforms and +rightdir for relative aim.
			v.aimX, v.aimY, v.aimZ = -ox, y * 0.5 + oy, oz
			if v.aimY <= 0 and y + oy > 0 then
				v.aimY = math.min(2, (y + oy) * 0.5)
			end
		end
		fullVolumes[unitDefID] = v
	end
	return v
end

local function setAim(unitID, v, scale)
	local mid = v[2] * 0.5
	spSetUnitMidAndAimPos(unitID, 0, mid * scale, 0, v.aimX or 0, (v.aimY or mid) * scale, v.aimZ or 0, true)
end

local function setVolume(unitID, v, scale)
	local kind, axis = v[7], v[9]
	if scale < 1 then
		-- Recoil forces equal radii. Use a short cylinder or box so a
		-- nanoframe can grow vertically without changing its footprint.
		if kind == SPHERE then
			kind, axis = CYLINDER, Y_AXIS
		elseif kind == CYLINDER and axis ~= Y_AXIS then
			kind = BOX
		end
	end
	spSetUnitCollisionVolumeData(unitID, v[1], v[2] * scale, v[3],
		v[4], v[5] * scale, v[6], kind, v[8], axis)
	setAim(unitID, v, scale)
end

local function updateBuild(unitID, build, progress)
	local scale = math.max(0.1, math.min(1, progress / FULL_SIZE_PROGRESS))
	if scale ~= build.scale then
		build.scale = scale
		setVolume(unitID, build.volume, scale)
	end
end

local function trackBuild(unitID, unitDefID, progress)
	local build = {volume = fullVolume(unitID, unitDefID)}
	builds[unitID % UPDATE_PERIOD][unitID] = build
	updateBuild(unitID, build, progress)
end

local function updatePopup(unitID, popup)
	local volume = spGetUnitArmored(unitID) and popup.states.closed or popup.states.open
	if volume ~= popup.current then
		popup.current = volume
		setVolume(unitID, volume, 1)
	end
end

function gadget:UnitCreated(unitID, unitDefID)
	-- Aircraft movement uses model radius separately from the weapon hit volume.
	local def = UnitDefs[unitDefID]
	if def.canFly then
		if def.transportCapacity > 0 then
			Spring.SetUnitRadiusAndHeight(unitID, 16, 16)
		else
			local radius = Spring.GetUnitRadius(unitID)
			local factor = radius > 120 and 0.25 or radius > 60 and 0.375 or 0.40
			Spring.SetUnitRadiusAndHeight(unitID, radius * factor, Spring.GetUnitHeight(unitID) * factor)
		end
	end

	local beingBuilt, progress = spGetUnitIsBeingBuilt(unitID)
	if beingBuilt then
		trackBuild(unitID, unitDefID, progress)
	end
end

function gadget:UnitFinished(unitID, unitDefID)
	local phase = unitID % UPDATE_PERIOD
	local build = builds[phase][unitID]
	builds[phase][unitID] = nil
	local volume = fullVolume(unitID, unitDefID)
	local states = popups[unitDefID]
	if states then
		if spGetUnitArmored(unitID) then
			volume = states.closed
		end
		deployed[phase][unitID] = {states = states, current = volume}
	end
	if (states and volume == states.closed) or (build and build.scale ~= 1) then
		setVolume(unitID, volume, 1)
	elseif not build then
		-- Fully built spawns already have their UnitDef volume.
		setAim(unitID, volume, 1)
	end
end

function gadget:UnitReverseBuilt(unitID, unitDefID)
	deployed[unitID % UPDATE_PERIOD][unitID] = nil
	local _, progress = spGetUnitIsBeingBuilt(unitID)
	trackBuild(unitID, unitDefID, progress)
end

function gadget:UnitDestroyed(unitID)
	local phase = unitID % UPDATE_PERIOD
	builds[phase][unitID] = nil
	deployed[phase][unitID] = nil
end

function gadget:GameFrame(n)
	local phase = n % UPDATE_PERIOD
	for unitID, popup in pairs(deployed[phase]) do
		updatePopup(unitID, popup)
	end
	for unitID, build in pairs(builds[phase]) do
		local _, progress = spGetUnitIsBeingBuilt(unitID)
		if progress then
			updateBuild(unitID, build, progress)
		end
	end
end

-- Map features and wrecks retain their own scale rules.
local mapFeatures
local spGetFeatureCollisionData = Spring.GetFeatureCollisionVolumeData
local spSetFeatureCollisionData = Spring.SetFeatureCollisionVolumeData
local spSetFeatureRadiusAndHeight = Spring.SetFeatureRadiusAndHeight

local function scaleFeature(id, initial)
	local model = (FeatureDefs[Spring.GetFeatureDefID(id)].modelpath or ""):lower()
	if model == "" and (not initial or mapFeatures) then return end
	local p = mapFeatures and mapFeatures[model:match("/(.+)")]
	if p then
		spSetFeatureCollisionData(id, p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[8], p[9])
		spSetFeatureRadiusAndHeight(id, math.min(p[1], p[3]) * 0.5, p[2])
		return
	end

	local x, y, z, ox, oy, oz, kind, test, axis = spGetFeatureCollisionData(id)
	if initial and mapFeatures then
		if model:find(".s3o", 1, true) and kind == SPHERE then
			spSetFeatureCollisionData(id, x, y * 0.75, z, ox, oy - y * 0.09, oz, CYLINDER, test, Y_AXIS)
		end
		return
	end

	local radius = Spring.GetFeatureRadius(id)
	local rs, hs, shift
	if initial then
		rs = radius > 47 and 0.68 or 0.75
		hs = radius > 47 and 0.60 or 0.67
		shift = 0.1323529 * rs
	else
		rs = radius > 47 and 0.68 or 0.50
		hs, shift = rs, 0.08
	end
	if kind == SPHERE then
		spSetFeatureCollisionData(id, x * rs, y * hs, z * rs, ox, oy - y * shift, oz, kind, test, axis)
	end
	spSetFeatureRadiusAndHeight(id, radius * rs, Spring.GetFeatureHeight(id) * hs)
end

function gadget:Initialize()
	local path = "LuaRules/Configs/DynCVmapCFG/" .. Game.mapName .. ".lua"
	if VFS.FileExists(path) then
		mapFeatures = VFS.Include(path)
	end
	for _, id in ipairs(Spring.GetAllFeatures()) do
		scaleFeature(id, true)
	end
end

function gadget:FeatureCreated(id)
	scaleFeature(id, false)
end
