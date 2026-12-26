--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
	return {
		name      = "Light Effects",
		version   = 5,
		desc      = "Creates projectile, laser and explosion lights and sends them to the deferred renderer.",
		author    = "Floris (original by beherith)",
		date      = "May 2017",
		license   = "GPL V2",
		layer     = 0,
		enabled   = true,
		handler = true
	}
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local spGetAllProjectiles         = Spring.GetAllProjectiles
local spGetVisibleProjectiles     = Spring.GetVisibleProjectiles
local spGetProjectilePosition     = Spring.GetProjectilePosition
local spGetProjectileDefID        = Spring.GetProjectileDefID
local spGetPieceProjectileParams  = Spring.GetPieceProjectileParams
local spGetProjectileVelocity     = Spring.GetProjectileVelocity
local spGetProjectileDirection    = Spring.GetProjectileDirection
local spGetProjectileTimeToLive   = Spring.GetProjectileTimeToLive
local spGetGroundHeight           = Spring.GetGroundHeight

local FADE_TIME = 5

local globalLightMult = 1.3
local globalRadiusMult = 1.3
local globalLightMultLaser = 1.4
local globalRadiusMultLaser = 0.9
local globalLifeMult = 0.65

local enableHeatDistortion = true
local enableDeferred = true
local enableNanolaser = true

local projectileLightTypes, weaponConf = {}, {}
local gibParams, lastCollectionFrame, customLightsDirty
local explosionLightsCount, explosionLights = 0, {}
local customBeamLightsCount, customBeamLights = 0, {}

--------------------------------------------------------------------------------
-- Weapon light profiles

local function GetColor(override, visuals)
	if override then
		local r, g, b = override:match("(%S+)%s+(%S+)%s+(%S+)")
		return tonumber(r), tonumber(g), tonumber(b)
	end
	return visuals.colorR, visuals.colorG, visuals.colorB
end

local function ProjectileProfile(def, custom, visuals)
	if custom.light_skip or custom.fake_weapon then return end

	local kind, size, area = def.type, def.size, def.damageAreaOfEffect
	local laser = kind == 'BeamLaser' or kind == 'LightningCannon' or kind == 'LaserCannon'
	local radius, mult = 100, 0.08
	local profile = {type = kind}

	if kind == 'Cannon' then
		if custom.single_hit then
			profile.beamOffset = 1
			profile.beam = true
		else
			radius = 120 * (size * 0.4 + area * 0.025)
			mult = math.min(0.08, 0.02 * (size * 0.66 + area * 0.012))
		end
	elseif kind == 'LaserCannon' then
		radius = 70 * size
	elseif kind == 'DGun' then
		radius, mult = 500, 0.28
	elseif kind == 'MissileLauncher' then
		radius = 125 * (size + area * 0.01)
		mult = 0.01 + size / 55
	elseif kind == 'StarburstLauncher' then
		radius = 250
	elseif kind == 'Flame' then
		radius, mult = 70 * size, 0.05
	elseif kind == 'LightningCannon' then
		radius = 70 * size
		profile.beam = true
	elseif kind == 'BeamLaser' then
		radius = 16 * size * size * size
		profile.beam = true
		if def.beamTTL > 2 then
			profile.fadeTime = def.beamTTL
			profile.fadeOffset = 0
		end
	end

	if custom.light_beam_mult then
		profile.beam = true
		profile.beamOffset = 1
		profile.beamMult = tonumber(custom.light_beam_mult)
		profile.beamMultFrames = tonumber(custom.light_beam_mult_frames)
	end
	if custom.light_fade_time and custom.light_fade_offset then
		profile.fadeTime = tonumber(custom.light_fade_time)
		profile.fadeOffset = tonumber(custom.light_fade_offset)
	end
	profile.groundHeightLimit = tonumber(custom.light_ground_height)
	profile.beamStartOffset = tonumber(custom.light_beam_start)
	profile.beamOffset = tonumber(custom.light_beam_offset) or profile.beamOffset

	radius = (tonumber(custom.light_radius) or radius) * (tonumber(custom.light_radius_mult) or 1)
	mult = (tonumber(custom.light_opacity) or mult) * (tonumber(custom.light_mult) or 1)
	if kind == 'Cannon' then profile.glowradius = radius end
	profile.radius = radius * globalRadiusMult * (laser and globalRadiusMultLaser or 1)
	if profile.radius <= 0 then return end
	mult = mult * globalLightMult * (laser and globalLightMultLaser or 1)

	-- Preserve the existing extra blue contribution in both the base color and intensity.
	local r, g, b = GetColor(custom.light_color, visuals)
	profile.r = (r + 0.1) * mult
	profile.g = (g + 0.1) * mult
	profile.b = (b * 1.6 + 0.1) * 1.6 * mult
	if kind == 'StarburstLauncher' then
		-- Both phases can be visible at once for different missiles of this weapon.
		profile.cruise = {
			type = kind, r = profile.r, g = profile.g, b = profile.b,
			radius = profile.radius * 0.6,
		}
	end
	-- Most weapons only need the new position of a continuing projectile.
	profile.positionOnly = not (profile.beam or profile.groundHeightLimit or profile.fadeTime or profile.cruise)
	return profile
end

local function ExplosionProfile(def, custom, visuals)
	if custom.expl_light_skip then return end

	local area = def.damageAreaOfEffect
	local radius = area * 4.5 * globalRadiusMult
	local mult = (tonumber(custom.expl_light_opacity) or (0.35 + radius / 2400)) * globalLightMult
	local life = tonumber(custom.expl_light_life) or (14 * (0.8 + radius / 1200)) * globalLifeMult
	mult = mult * (tonumber(custom.expl_light_mult) or 1)
	life = life * (tonumber(custom.expl_light_life_mult) or 1)
	if custom.expl_light_radius then
		radius = tonumber(custom.expl_light_radius) * globalRadiusMult
	end
	radius = radius * (tonumber(custom.expl_light_radius_mult) or 1)
	local heatRadius = area * 0.5 * (tonumber(custom.expl_light_heat_radius_mult) or 1)
	local heatLife = 13 * (0.8 + heatRadius / 1200) + heatRadius / 4
	local heatType = def.paralyzer and 'paralyzer'
	local yoffset
	if def.type == 'BeamLaser' then
		local damage = def.damages[Game.armorTypes.default] or 20
		radius = radius * 3.5 + damage / 16
		life = life + damage / 300
		mult = (0.12 + damage / 15000 + radius / 10000) * globalLightMult
		yoffset = 5 + radius / 250
	else
		if def.type == 'Flame' then
			heatType = 'flame'
			radius, mult = radius * 0.66, mult * 0.66
		end
		yoffset = 15 + radius / 35
	end

	local r, g, b = GetColor(custom.expl_light_color, visuals)
	return {
		type = 'explosion', r = r, g = g, b = b, radius = radius,
		life = life, orgMult = mult, yoffset = yoffset,
		heatType = heatType, heatradius = heatRadius,
		heatlife = heatLife * (tonumber(custom.expl_light_heat_life_mult) or 1),
		heatstrength = (1 + heatRadius / 30) * (tonumber(custom.expl_light_heat_strength_mult) or 1),
		noheatdistortion = custom.expl_noheatdistortion,
	}
end

-- Several light sliders can change in one preset. Rebuild once before the
-- first collection or weapon event that needs the new values.
local profilesDirty = true
local function LoadWeaponDefs()
	profilesDirty = false
	lastCollectionFrame = nil
	-- Recoil builds a table for each read of customParams, visuals and damages.
	for id = 1, #WeaponDefs do
		local def = WeaponDefs[id]
		local custom, visuals = def.customParams, def.visuals
		local profile = ProjectileProfile(def, custom, visuals)
		projectileLightTypes[id] = profile
		weaponConf[id] = ExplosionProfile(def, custom, visuals)
		if profile and profile.type == 'DGun' then profile.heat = weaponConf[id] end
	end
	gibParams = {
		r = 0.145 * globalLightMult, g = 0.1 * globalLightMult, b = 0.05 * globalLightMult,
		radius = 75 * globalRadiusMult, gib = true,
	}
end

--------------------------------------------------------------------------------
-- Projectile collection

local function InterpolateBeam(x, y, z, dx, dy, dz)
	local finalDx, finalDy, finalDz = 0, 0, 0
	for i = 1, 10 do
		dx, dy, dz = dx * 0.5, dy * 0.5, dz * 0.5
		local h = spGetGroundHeight(x + dx + finalDx, z + dz + finalDz)
		if h < y + dy + finalDy then
			finalDx, finalDy, finalDz = finalDx + dx, finalDy + dy, finalDz + dz
		end
	end
	return finalDx, finalDy, finalDz
end

local function UpdateBeam(light, profile, ttl)
	-- Recoil stores the beam's displacement in its velocity.
	local dx, dy, dz = spGetProjectileVelocity(light.pID)
	if not dx then return false end
	if profile.beamMult then
		local mult = profile.beamMult
		local frames = profile.beamMultFrames
		if frames and frames > 0 then
			light.maxTTL = math.max(light.maxTTL or ttl, ttl)
			mult = mult * math.min(1, (light.maxTTL - ttl) / frames)
		end
		dx, dy, dz = mult * dx, mult * dy, mult * dz
	end
	local x, y, z = light.px, light.py, light.pz
	if y + dy < -800 then
		light.usesTerrain = true
		dx, dy, dz = InterpolateBeam(x, y, z, dx, dy, dz)
	end
	if profile.beamOffset then
		local m = profile.beamOffset
		x, y, z = x - dx * m, y - dy * m, z - dz * m
	end
	if profile.beamStartOffset then
		local m = profile.beamStartOffset
		x, y, z = x + dx * m, y + dy * m, z + dz * m
		dx, dy, dz = dx * (1 - m), dy * (1 - m), dz * (1 - m)
	end
	light.px, light.py, light.pz = x, y, z
	light.dx, light.dy, light.dz = dx, dy, dz
	return true
end

local function HeatScale(x, y, z)
	local cx, cy, cz = Spring.GetCameraPosition()
	return 1000 / math.max(1, math.diag(x - cx, y - cy, z - cz))
end

local function AddDGunHeat(conf, x, y, z)
	local lups = WG.Lups
	if enableHeatDistortion and not conf.noheatdistortion and lups
			and lups.DistortionsEnabled() and Spring.IsSphereInView(x, y, z, 100) then
		lups.AddParticles('JitterParticles2', {
			layer = -35, life = conf.heatlife / 4, pos = {x, y, z},
			size = conf.heatradius * 1.5, sizeGrowth = 0.2,
			strength = conf.heatstrength * 0.5 * HeatScale(x, y, z),
			animSpeed = 1.3, heat = 1, force = {0, 0.35, 0},
		})
	end
end

-- Keep one record per visible or fading projectile. Expired records move to the
-- tail of the dense list for reuse without scanning all previously used IDs.
local projectileByID, projectilePool, activeCount, scan = {}, {}, 0, false

local function UpdateProjectile(id, light, weaponID, profile)
	if not weaponID then
		local flags = spGetPieceProjectileParams(id)
		if flags and flags % 32 >= 16 then profile = gibParams end -- FIRE
	end
	if not profile then return end
	local x, y, z = spGetProjectilePosition(id)
	if not x then return end
	if not profile.beam and profile.groundHeightLimit
			and y - math.max(spGetGroundHeight(x, z), 0) > profile.groundHeightLimit then
		return
	end

	if not light then
		activeCount = activeCount + 1
		light = projectilePool[activeCount] or {}
		projectilePool[activeCount] = light
		projectileByID[id] = light
		light.pID = id
		light.dx, light.dy, light.dz = nil, nil, nil
		light.maxTTL = nil
	end
	light.px, light.py, light.pz = x, y, z
	light.param = profile
	light.beam = profile.beam
	light.fadeEnd = nil
	light.usesTerrain = profile.groundHeightLimit
	light.colMult = 1

	local ttl
	if profile.fadeTime or profile.beamMultFrames then
		ttl = spGetProjectileTimeToLive(id) or 0
		if profile.fadeTime and profile.fadeTime > 0 then
			light.colMult = math.max(0, (ttl + profile.fadeOffset) / profile.fadeTime)
		end
	end
	if profile.beam then
		if not UpdateBeam(light, profile, ttl) then return end
	elseif profile.cruise then
		local dirX, _, dirZ = spGetProjectileDirection(id)
		if dirX ~= 0 or dirZ ~= 0 then light.param = profile.cruise end
	end
	return light
end

local function CollectFades(frame, points, count, unchanged)
	for i = activeCount, 1, -1 do
		local light = projectilePool[i]
		if light.drawn ~= scan then
			light.drawn = nil
			if light.beam or light.colMult <= 0 or (light.fadeEnd and frame >= light.fadeEnd) then
				unchanged = false
				projectileByID[light.pID] = nil
				projectilePool[i], projectilePool[activeCount] = projectilePool[activeCount], light
				activeCount = activeCount - 1
			else
				if not light.fadeEnd then
					unchanged = false
					light.fadeEnd = frame + FADE_TIME
					light.startColMult = light.colMult
					light.py = light.py + 10
				end
				light.colMult = light.startColMult * (light.fadeEnd - frame) / FADE_TIME
				count = count + 1
				unchanged = unchanged and points[count] == light
				points[count] = light
			end
		end
	end
	return count, unchanged
end

local function CollectCustomLights(source, frame, target, count)
	for id, light in pairs(source) do
		local mult = light.orgMult
		if light.life and not light.nofade then
			local progress = light.life > 0 and 1 - (frame - light.frame) / light.life or 0
			-- Fast initial falloff that eases towards the end.
			mult = mult * (progress * progress * progress + progress * 1.4) / 2.4
		end
		if mult <= 0 then
			source[id] = nil
		else
			light.colMult = mult
			count = count + 1
			target[count] = light
		end
	end
	return count
end

-- Recoil culls synced projectile positions using the camera frustum and
-- ally-team LOS. These can change between draws even if the game is paused.
local cache = {}
local heatLights, heatCount = {}, 0
function widget:UnsyncedHeightMapUpdate()
	-- Re-evaluate beams clipped by the terrain and height-limited projectiles.
	cache.beams = nil
end

local nextIdleProbe = 0
local function VisibleIDs(frame, reusable)
	local team = Spring.GetLocalAllyTeamID()
	local _, fullView = Spring.GetSpectatingState()
	local sameObserver = cache.team == team and cache.fullView == fullView
	cache.team, cache.fullView = team, fullView
	if reusable and sameObserver and cache.empty then return cache.ids end

	-- Avoid traversing the camera grid on an empty battlefield. Probe the
	-- synced list once per tick at most, backing off for a second if any
	-- projectiles are active elsewhere. Never use offscreen IDs for lights.
	if activeCount == 0 and frame >= nextIdleProbe and spGetAllProjectiles then
		local all = spGetAllProjectiles()
		if not all[1] then
			cache.empty, cache.x = true, nil
			return all
		end
		nextIdleProbe = frame + 30
	end
	cache.empty = false

	local x, y, z = Spring.GetCameraPosition()
	local rx, ry, rz = Spring.GetCameraRotation()
	local v, h = Spring.GetCameraFOV()
	if reusable and sameObserver and cache.x == x and cache.y == y and cache.z == z
			and cache.rx == rx and cache.ry == ry and cache.rz == rz
			and cache.v == v and cache.h == h then
		return cache.ids
	end
	cache.x, cache.y, cache.z = x, y, z
	cache.rx, cache.ry, cache.rz = rx, ry, rz
	cache.v, cache.h = v, h
	return spGetVisibleProjectiles()
end

local function SameIDs(a, b)
	if a == b then return true end
	if not a or not b or #a ~= #b then return false end
	for i = 1, #a do
		if a[i] ~= b[i] then return false end
	end
	return true
end

local function CollectProjectiles(projectiles, frame, sameFrame, beams, beamCount, points, pointCount, unchanged)
	local prefix = beamCount + pointCount
	-- A boolean alternates on each scan. Hidden records are reset to nil,
	-- so they cannot match either mark until actually seen again.
	scan = not scan
	heatCount = 0
	for i = 1, projectiles and #projectiles or 0 do
		local id = projectiles[i]
		local light = projectileByID[id]
		if not sameFrame or not light or light.fadeEnd or light.usesTerrain then
			-- Synced projectile IDs can be recycled. Only reuse static fields
			-- after checking the current profile, including preset changes.
			local weaponID = spGetProjectileDefID(id)
			local profile = projectileLightTypes[weaponID]
			if light and light.param == profile and profile.positionOnly and not light.fadeEnd then
				local x, y, z = spGetProjectilePosition(id)
				if x then
					light.px, light.py, light.pz = x, y, z
				else
					light = nil
				end
			else
				light = UpdateProjectile(id, light, weaponID, profile)
			end
			if light then unchanged = false end
		end

		if light then
			light.drawn = scan
			if light.beam then
				beamCount = beamCount + 1
				unchanged = unchanged and beams[beamCount] == light
				beams[beamCount] = light
			else
				pointCount = pointCount + 1
				unchanged = unchanged and points[pointCount] == light
				points[pointCount] = light
				if light.param.heat then
					heatCount = heatCount + 1
					heatLights[heatCount] = light
				end
			end
		else
			-- A still-visible projectile that fails a filter must not start a fade.
			local previous = projectileByID[id]
			if previous then previous.colMult = 0 end
		end
	end

	-- Recoil emits each visible ID once. If every record was seen, none
	-- can start or continue a fade, so skip the pass through the pool.
	if beamCount + pointCount - prefix < activeCount then
		pointCount, unchanged = CollectFades(frame, points, pointCount, unchanged)
	end
	return beamCount, pointCount, unchanged
end

local function GetProjectileLights(beams, beamCount, points, pointCount)
	if not enableDeferred then return beams, beamCount, points, pointCount, false end
	if profilesDirty then LoadWeaponDefs() end
	local frame = Spring.GetGameFrame()
	local sameFrame = lastCollectionFrame == frame
	lastCollectionFrame = frame
	-- Only the first collector owns the full prefix of both output arrays.
	local first = beamCount == 0 and pointCount == 0
	local unchanged = sameFrame and first and not customLightsDirty
	local reusable = sameFrame and first and cache.beams == beams and cache.points == points
	local projectiles = VisibleIDs(frame, reusable)
	-- A moving camera still needs Recoil's visibility test. If the result
	-- has the same IDs in the same order, all synced data is still current.
	local reuse = reusable and SameIDs(projectiles, cache.ids)
	if reuse then
		beamCount, pointCount = cache.projectileBeams, cache.projectilePoints
	else
		beamCount, pointCount, unchanged = CollectProjectiles(projectiles, frame, sameFrame,
			beams, beamCount, points, pointCount, unchanged)
		cache.beams, cache.points, cache.ids = first and beams or nil, points, projectiles
		cache.projectileBeams, cache.projectilePoints = beamCount, pointCount
	end
	-- D-Gun distortion particles are emitted on every draw.
	for i = 1, heatCount do
		local light = heatLights[i]
		AddDGunHeat(light.param.heat, light.px, light.py, light.pz)
	end
	if reuse and unchanged then return beams, cache.beamCount, points, cache.pointCount, true end
	customLightsDirty = false
	beamCount = CollectCustomLights(customBeamLights, frame, beams, beamCount)
	pointCount = CollectCustomLights(explosionLights, frame, points, pointCount)
	cache.beamCount, cache.pointCount = beamCount, pointCount
	return beams, beamCount, points, pointCount, unchanged
end

--------------------------------------------------------------------------------
-- Custom lights

local function EditLightParams(light, changes)
	customLightsDirty = true
	for field, value in pairs(changes) do
		if type(value) == 'table' and type(light[field]) == 'table' then
			EditLightParams(light[field], value)
		else
			light[field] = value
		end
	end
end

local function RemoveCustomLight(lights, id, life)
	local light = lights[id]
	if not light then return end
	customLightsDirty = true
	if life and life > 0 then
		light.nofade = nil
		light.life = life
		light.frame = Spring.GetGameFrame()
	else
		lights[id] = nil
	end
end

local function CreateBeamLight(name, x, y, z, dx, dy, dz, radius, rgba)
	if name == 'nano' and not enableNanolaser then return false end
	if y + dy < -800 then
		dx, dy, dz = InterpolateBeam(x, y, z, dx, dy, dz)
	end
	customLightsDirty = true
	customBeamLightsCount = customBeamLightsCount + 1
	customBeamLights[customBeamLightsCount] = {
		nofade = true, beam = true, frame = Spring.GetGameFrame(),
		px = x, py = y, pz = z, dx = dx, dy = dy, dz = dz,
		orgMult = rgba[4], colMult = rgba[4],
		param = {r = rgba[1], g = rgba[2], b = rgba[3], radius = radius},
	}
	return customBeamLightsCount
end

local function EditBeamLight(id, changes)
	if customBeamLights[id] then EditLightParams(customBeamLights[id], changes) end
end

local function RemoveBeamLight(id, life)
	RemoveCustomLight(customBeamLights, id, life)
end

local function CreateLight(x, y, z, radius, rgba)
	customLightsDirty = true
	explosionLightsCount = explosionLightsCount + 1
	explosionLights[explosionLightsCount] = {
		nofade = true, frame = Spring.GetGameFrame(),
		px = x, py = y, pz = z, orgMult = rgba[4],
		param = {type = 'explosion', r = rgba[1], g = rgba[2], b = rgba[3], radius = radius},
	}
	return explosionLightsCount
end

local function EditLight(id, changes)
	if explosionLights[id] then EditLightParams(explosionLights[id], changes) end
end

local function RemoveLight(id, life)
	RemoveCustomLight(explosionLights, id, life)
end

--------------------------------------------------------------------------------
-- Weapon effects

local function GadgetWeaponExplosion(px, py, pz, weaponID)
	if profilesDirty then LoadWeaponDefs() end
	local conf = weaponConf[weaponID]
	if not conf then return end
	local lups = WG.Lups
	if enableDeferred then
		customLightsDirty = true
		explosionLightsCount = explosionLightsCount + 1
		explosionLights[explosionLightsCount] = {
			life = conf.life, orgMult = conf.orgMult, frame = Spring.GetGameFrame(),
			px = px, py = py + conf.yoffset, pz = pz, param = conf,
		}
	elseif lups then
		lups.AddParticles('GroundFlash', {
			worldspace = true, layer = -35, life = conf.life, pos = {px, py + 10, pz},
			size = conf.radius / 2.2, sizeGrowth = 0,
			colormap = {{conf.r, conf.g, conf.b, conf.orgMult * 1.33}},
			texture = 'LuaUI/Images/glow2.dds',
		})
	end

	if py <= 0 or not enableHeatDistortion or conf.radius <= 80 or conf.noheatdistortion
			or not lups or not lups.DistortionsEnabled() or not Spring.IsSphereInView(px, py, pz, 100) then
		return
	end

	local strength, animSpeed, life, heat, sizeGrowth, size, force
	if conf.heatType == 'paralyzer' then
		strength, animSpeed, heat, sizeGrowth = 10, 0.1, 15, 0
		life = conf.life * 0.6 + conf.radius / 80
		size = conf.radius / 16
		force = {0, 0.15, 0}
	elseif conf.heatType == 'flame' then
		strength, animSpeed, heat, sizeGrowth = 1 + conf.life / 25, 1.3, 8, 0.6
		life = conf.life * 0.64 + conf.radius / 90
		size = conf.radius / 2.35
		force = {1, 5.5, 1}
	else
		strength, animSpeed, heat, sizeGrowth = conf.heatstrength, 1.3, 1, 0.6
		life, size = conf.heatlife, conf.heatradius
		force = {0, 0.35, 0}
	end
	local scale = HeatScale(px, py, pz)
	if size * scale > 5 then
		lups.AddParticles('JitterParticles2', {
			layer = -35, life = life, pos = {px, py + 10, pz},
			size = size, sizeGrowth = sizeGrowth, strength = strength * scale,
			animSpeed = animSpeed, heat = heat, force = force,
		})
	end
end

local function GadgetWeaponBarrelfire(px, py, pz, weaponID)
	if profilesDirty then LoadWeaponDefs() end
	local conf = weaponConf[weaponID]
	if not enableDeferred or not conf then return end
	customLightsDirty = true
	explosionLightsCount = explosionLightsCount + 1
	explosionLights[explosionLightsCount] = {
		life = (2.5 + conf.life / 4) * globalLifeMult,
		orgMult = 0.44 + conf.orgMult * 0.4,
		frame = Spring.GetGameFrame(), px = px, py = py, pz = pz,
		param = {
			type = 'explosion', r = conf.r, g = conf.g, b = conf.b,
			radius = 20 + conf.radius * 0.44,
		},
	}
end

--------------------------------------------------------------------------------
-- Widget API

local lights = {
	collect = GetProjectileLights,
	createLight = CreateLight, editLight = EditLight, removeLight = RemoveLight,
	createBeamLight = CreateBeamLight, editBeamLight = EditBeamLight, removeBeamLight = RemoveBeamLight,
	getGlobalBrightness = function() return globalLightMult end,
	getGlobalRadius = function() return globalRadiusMult end,
	getLaserBrightness = function() return globalLightMultLaser end,
	getLaserRadius = function() return globalRadiusMultLaser end,
	getLife = function() return globalLifeMult end,
	getHeatDistortion = function() return enableHeatDistortion end,
	getNanolaser = function() return enableNanolaser end,
	getDeferred = function() return enableDeferred end,
	setGlobalBrightness = function(value)
		if globalLightMult == value then return end
		globalLightMult = value
		profilesDirty = true
	end,
	setGlobalRadius = function(value)
		if globalRadiusMult == value then return end
		globalRadiusMult = value
		profilesDirty = true
	end,
	setLaserBrightness = function(value)
		if globalLightMultLaser == value then return end
		globalLightMultLaser = value
		profilesDirty = true
	end,
	setLaserRadius = function(value)
		if globalRadiusMultLaser == value then return end
		globalRadiusMultLaser = value
		profilesDirty = true
	end,
	setLife = function(value)
		if globalLifeMult == value then return end
		globalLifeMult = value
		profilesDirty = true
	end,
	setHeatDistortion = function(value) enableHeatDistortion = value end,
	setNanolaser = function(value) enableNanolaser = value end,
	setDeferred = function(value)
		enableDeferred = value
		if not value then
			lastCollectionFrame = nil
			projectileByID, projectilePool, activeCount = {}, {}, 0
		end
	end,
}

function widget:Initialize()
	if WG.lighteffects == lights then return end
	if not WG.DeferredLighting_RegisterFunction then
		widgetHandler:EnableWidget("Deferred rendering")
	end
	WG.lighteffects = lights

	-- handler=true gives us the raw widget handler, which requires an owner.
	widgetHandler:RegisterGlobal(self, 'GadgetWeaponExplosion', GadgetWeaponExplosion)
	widgetHandler:RegisterGlobal(self, 'GadgetWeaponBarrelfire', GadgetWeaponBarrelfire)
	widgetHandler:RegisterGlobal(self, 'GadgetCreateLight', CreateLight)
	widgetHandler:RegisterGlobal(self, 'GadgetEditLight', EditLight)
	widgetHandler:RegisterGlobal(self, 'GadgetRemoveLight', RemoveLight)
	widgetHandler:RegisterGlobal(self, 'GadgetCreateBeamLight', CreateBeamLight)
	widgetHandler:RegisterGlobal(self, 'GadgetEditBeamLight', EditBeamLight)
	widgetHandler:RegisterGlobal(self, 'GadgetRemoveBeamLight', RemoveBeamLight)
end

function widget:Shutdown()
	if WG.lighteffects == lights then WG.lighteffects = nil end
end

function widget:GetConfigData()
	return {
		globalLightMult = globalLightMult,
		globalRadiusMult = globalRadiusMult,
		globalLightMultLaser = globalLightMultLaser,
		globalRadiusMultLaser = globalRadiusMultLaser,
		globalLifeMult = globalLifeMult,
		enableHeatDistortion = enableHeatDistortion,
		enableDeferred = enableDeferred,
		enableNanolaser = enableNanolaser,
		resetted = 1.4,
	}
end

function widget:SetConfigData(data)
	if data.resetted ~= 1.4 or data.globalLifeMult == nil then return end
	globalLightMult = data.globalLightMult or globalLightMult
	globalRadiusMult = data.globalRadiusMult or globalRadiusMult
	globalLightMultLaser = data.globalLightMultLaser or globalLightMultLaser
	globalRadiusMultLaser = data.globalRadiusMultLaser or globalRadiusMultLaser
	globalLifeMult = data.globalLifeMult
	if data.enableHeatDistortion ~= nil then enableHeatDistortion = data.enableHeatDistortion end
	if data.enableDeferred ~= nil then lights.setDeferred(data.enableDeferred) end
	if data.enableNanolaser ~= nil then enableNanolaser = data.enableNanolaser end
	profilesDirty = true
end
