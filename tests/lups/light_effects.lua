-- Exercise the LuaUI light collector without a renderer or a live game.
local frame, visible = 0, {}
local calls, globals, particles = {}, {}, {}
local function hit(key)
    calls[key] = (calls[key] or 0) + 1
end
local function weapon(kind, params)
    return {
        type = kind, damageAreaOfEffect = 40, size = 2,
        beamTTL = 10, damages = {[0] = 160},
        visuals = {colorR = 0.9, colorG = 0.2, colorB = 0.1},
        customParams = params or {},
    }
end
local defs = {
    weapon("StarburstLauncher", {light_radius = "200", light_radius_mult = "1.5"}),
    weapon("Cannon", {light_ground_height = "30", light_fade_time = "10", light_fade_offset = "0"}),
    weapon("BeamLaser", {light_beam_start = "0.25"}),
    weapon("DGun", {expl_light_color = "1 0.45 0.45", expl_light_life = "10"}),
    weapon("MissileLauncher", {light_skip = "1", expl_light_skip = "1"}),
}
-- Reading a weapon's customParams materializes a table in Recoil.
local firstParams, profileReads = defs[1].customParams, 0
defs[1].customParams = nil
setmetatable(defs[1], {__index = function(_, key)
    if key == "customParams" then
        profileReads = profileReads + 1
        return firstParams
    end
end})
local projectiles = {
    [1] = {weapon = 1}, [2] = {weapon = 1, horizontal = true},
    [3] = {weapon = 2, height = 50}, [4] = {weapon = 3},
    [5] = {weapon = 4}, [6] = {weapon = 5},
    [7] = {flags = 24}, [8] = {flags = 8}, [9] = {weapon = 2, missing = true},
}
local env = setmetatable({
    widget = {}, WG = {}, WeaponDefs = defs, Game = {armorTypes = {default = 0}},
    math = setmetatable({
        diag = function(x, y, z) return math.sqrt(x*x + y*y + z*z) end,
    }, {__index = math}),
    widgetHandler = {
        EnableWidget = function(_, name)
            assert(name == "Deferred rendering")
            hit("enable")
        end,
        RegisterGlobal = function(_, owner, name, fn)
            assert(type(owner) == "table" and type(fn) == "function" and not globals[name])
            globals[name] = fn
        end,
    },
    Spring = {
        GetGameFrame = function() return frame end,
        GetVisibleProjectiles = function() hit("visible") return visible end,
        GetProjectileDefID = function(id) hit("def") return projectiles[id].weapon end,
        GetPieceProjectileParams = function(id) hit("flags") return projectiles[id].flags end,
        GetProjectilePosition = function(id)
            hit("position")
            if not projectiles[id].missing then return 13, projectiles[id].height or 40, 87 end
        end,
        GetProjectileDirection = function(id) return projectiles[id].horizontal and 1 or 0, 1, 0 end,
        GetProjectileTimeToLive = function() hit("ttl") return 4 end,
        GetProjectileVelocity = function() return 100, 8, 24 end,
        GetGroundHeight = function(x, z)
            assert(x == 13 and z == 87)
            hit("ground")
            return 20
        end,
        GetCameraPosition = function() hit("camera") return 13, 1040, 87 end,
        IsSphereInView = function() hit("sphere") return true end,
    },
}, {__index = _G})
env.WG.Lups = {
    DistortionsEnabled = function() hit("heat") return true end,
    AddParticles = function(class, options)
        particles[#particles + 1] = {class = class, options = options}
    end,
}

setfenv(assert(loadfile("luaui/widgets/gfx_light_effects.lua")), env)()
local widget = env.widget
widget:SetConfigData({
    resetted = 1.4, globalLifeMult = 0.65, globalLightMult = 1.5,
    globalRadiusMult = 1.2, globalLightMultLaser = 2, globalRadiusMultLaser = 0.5,
})
widget:Initialize()
widget:Initialize()
local lights = env.WG.lighteffects
assert(calls.enable == 1 and lights.getLaserBrightness() == 2 and lights.getGlobalBrightness() == 1.5)
assert(globals.GadgetCreateLight == lights.createLight and globals.GadgetEditBeamLight == lights.editBeamLight)

local beams, points = {}, {}
local function collect(b, p)
    calls = {}
    local returnedBeams, nb, returnedPoints, np, unchanged = lights.collect(beams, 0, points, 0)
    assert(returnedBeams == beams and returnedPoints == points)
    assert(nb == b and np == p, ("expected %d/%d lights, got %d/%d"):format(b, p, nb, np))
    assert(type(unchanged) == "boolean")
    return unchanged
end
local function near(a, b)
    assert(math.abs(a - b) < 1e-6, ("%f ~= %f"):format(a, b))
end

visible = {1, 2, 3, 4, 6, 7, 8, 9}
assert(not collect(1, 4))
assert(calls.def == 8 and calls.position == 6 and calls.flags == 2)
assert(calls.ttl == 2 and calls.ground == 1 and not calls.camera and not calls.heat)
local launch, cruise, shell, beam = points[1], points[2], points[3], beams[1]
near(launch.param.radius, 360)
near(cruise.param.radius, 216)
near(shell.param.glowradius, 216)
near(shell.param.radius, 259.2)
near(beam.param.radius, 76.8)
near(beam.param.r, 0.24)
assert(beam.px == 38 and beam.py == 42 and beam.pz == 93)
assert(beam.dx == 75 and beam.dy == 6 and beam.dz == 18)
assert(beam.colMult == 0.4 and shell.colMult == 0.4 and points[4].param.gib)

-- A reordering must preserve the live records, even with multiple draws per frame.
visible = {7, 4, 2, 3, 1}
assert(not collect(1, 4))
assert(calls.visible == 1 and calls.def == 1 and calls.position == 1 and calls.ground == 1)
assert(points[4] == launch and points[2] == cruise and points[3] == shell and beams[1] == beam)
projectiles[3].height = 51
assert(not collect(1, 3)) -- Height-filtered lights disappear without an afterglow.
projectiles[3].height = 50
visible = {1, 2, 7, 3}
assert(not collect(0, 4)) -- Beams do not leave afterglows.
visible = {1, 2, 7}
assert(not collect(0, 4))
assert(collect(0, 4)) -- The first frame of the fade can be drawn repeatedly while paused.
assert(points[4].py == 60 and points[4].colMult == 0.4)
frame = 2
assert(not collect(0, 4))
near(points[4].colMult, 0.24)
frame = 5
assert(not collect(0, 3))

-- A paused camera can move. Recheck visibility on every draw, and refresh a
-- projectile as it returns to view instead of showing its previous afterglow.
assert(collect(0, 3))
assert(calls.visible == 1 and not calls.def and not calls.position)
visible = {2, 1, 7}
assert(not collect(0, 3))
assert(not calls.def and not calls.position)
visible = {2, 1}
assert(not collect(0, 3))
assert(points[3].py == 50)
visible = {2, 1, 7}
assert(not collect(0, 3))
assert(points[3].py == 40 and calls.position == 1)
assert(collect(0, 3))

local beforePreset = profileReads
lights.setGlobalBrightness(2)
lights.setGlobalRadius(1)
lights.setLaserBrightness(1)
lights.setLaserRadius(1.5)
visible = {1, 2, 7, 4, 5}
assert(not collect(1, 4))
assert(profileReads == beforePreset + 1, "a preset should rebuild all weapon profiles just once")
assert(calls.def == 5 and calls.heat == 1 and calls.camera == 1 and calls.sphere == 1)
assert(particles[1].class == "JitterParticles2" and particles[1].options.size == 30)
assert(points[1].param.radius == 300 and points[2].param.radius == 180)
assert(points[3].param.radius == 75 and points[3].param.r == 0.29)
assert(beams[1].param.radius == 192 and beams[1].param.r == 0.16)
assert(collect(1, 4))
assert(not calls.position and calls.heat == 1 and #particles == 2)
lights.setHeatDistortion(false)
assert(collect(1, 4))
assert(not calls.heat and #particles == 2)
lights.setGlobalRadius(1.2)
assert(not collect(1, 4))
near(points[1].param.radius, 360)
assert(collect(1, 4))
visible = {1, 2, 7, 5}
assert(not collect(0, 4)) -- A removed beam invalidates the batch even if all points match.

lights.setDeferred(false)
local _, nb, _, np = lights.collect(beams, 1, points, 4)
assert(nb == 1 and np == 4)
assert(not collect(0, 0))
assert(not calls.visible)
globals.GadgetWeaponExplosion(1, 0, 3, 4)
assert(particles[3].class == "GroundFlash")
lights.setDeferred(true)
visible = {}
globals.GadgetWeaponExplosion(1, 2, 3, 4)
globals.GadgetWeaponExplosion(1, 2, 3, 5)
globals.GadgetWeaponBarrelfire(4, 5, 6, 4)
assert(not collect(0, 2))
assert(not calls.heat and #particles == 3)
frame = frame + 5
collect(0, 1)
assert(points[1].param.g == 0.45 and points[1].px == 1 and points[1].py > 2)
near(points[1].colMult, points[1].orgMult * (0.125 + 0.7) / 2.4)
frame = frame + 5
collect(0, 0)

local rgba = {0.5, 0.4, 0.3, 0.2}
lights.setNanolaser(false)
assert(not lights.createBeamLight("nano", 1, 2, 3, 4, 5, 6, 40, rgba))
local customBeam = lights.createBeamLight("custom", 1, 2, 3, 4, 5, 6, 40, rgba)
local point = lights.createLight(7, 8, 9, 20, rgba)
assert(not collect(1, 1))
lights.editBeamLight(customBeam, {dy = 15})
lights.editLight(point, {param = {radius = 45}})
assert(not collect(1, 1))
assert(beams[1].dy == 15 and points[1].param.radius == 45 and points[1].param.g == 0.4)
lights.removeBeamLight(customBeam)
lights.removeLight(point, 2)
frame = frame + 1
collect(0, 1)
assert(points[1].colMult > 0 and points[1].colMult < 0.2)
frame = frame + 1
collect(0, 0)
local extra = lights.createLight(7, 8, 9, 20, rgba)
assert(not collect(0, 1))
lights.removeLight(extra)
assert(not collect(0, 0))
assert(collect(0, 0))
widget:Shutdown()
assert(not env.WG.lighteffects)
print("Light collector, fade, configuration and widget API tests passed")
