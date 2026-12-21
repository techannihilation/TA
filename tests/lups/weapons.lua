-- Exercise high-volume weapon events without requiring a graphics context.
local level, actions, effects, watched = 1, {}, {}, {}
local function emit(class, opts)
    local id = #effects + 1
    effects[id] = {class = class, options = opts}
    return id
end
local lups = {
    GetQuality = function() return level end,
    DistortionsEnabled = function() return level == 4 end,
    IsEffectEnabled = function(_, opts) return opts.priority <= level end,
    AddParticles = emit,
    AddParticlesArray = function(list)
        for _, opts in ipairs(list) do emit(opts.class, opts) end
    end,
    GetParticles = function(id) return effects[id] end,
    RemoveParticles = function(id) effects[id] = nil end,
}
local function loadGadget(name, synced)
    local env = setmetatable({
        gadget = {}, GG = {Lups = lups},
        gadgetHandler = {
            IsSyncedCode = function() return synced end,
            AddSyncAction = function(_, key, fn) actions[key] = fn end,
            RemoveSyncAction = function(_, key) actions[key] = nil end,
        },
        include = function() return {[10] = {{class = "Ribbon", options = {priority = 1}}}} end,
        Script = {SetWatchExplosion = function(id) watched[id] = true end},
        WeaponDefNames = {armguard_armfixed_gun = {
            id = 9, damageAreaOfEffect = 100, customParams = {lups_explodelife = "2"},
        }},
        UnitDefs = {{weapons = {{weaponDef = 1}}}},
        WeaponDefs = {{range = 100, duration = 1, projectilespeed = 3, customParams = {}}},
        gl = {DeleteTexture = function() end},
        Spring = {
            IsUnitIcon = function() return false end,
            GetUnitWeaponVectors = function() return 1, 2, 3, 0, 0, 1 end,
            GetUnitVelocity = function() return 0, 0, 0 end,
        },
        SendToUnsynced = function(key, ...) actions[key](key, ...) end,
    }, {__index = _G})
    setfenv(assert(loadfile("luarules/gadgets/lups_" .. name .. ".lua")), env)()
    if env.gadget.Initialize then env.gadget:Initialize() end
    return env.gadget
end
local waves = loadGadget("shockwaves", false)
local source = loadGadget("shockwaves", true)
local flames = loadGadget("flame_jitter", false)
assert(watched[9] and not watched[10])
for quality = 1, 4 do
    level, effects = quality, {}
    actions.flame_FlameShot(nil, 234, 1, 1)
    flames:GameFrame(10)
    assert(#effects == level - 1)
    for i, effect in ipairs(effects) do
        assert(effect.class == (level == 4 and i == 1 and "JitterParticles2" or "SimpleParticles2"))
    end
    source:Explosion(10, 0, 0, 0)
    source:Explosion(9, 0, 0, 0)
    if level == 4 then
        assert(#effects == 4 and effects[4].class == "ShockWave" and effects[4].options.life == 46)
    else
        assert(#effects == level - 1)
    end
end
waves:Shutdown()
flames:Shutdown()
assert(not next(actions))

local trails = loadGadget("projectiles", false)
effects = {}
actions.lupsProjectiles_AddProjectile(nil, 40, 100, 10)
actions.lupsProjectiles_AddProjectile(nil, 41, 100, 10)
assert(effects[1].options.projectile == 40 and effects[2].options.projectile == 41)
effects[1] = nil -- The effect can expire before ProjectileDestroyed.
actions.lupsProjectiles_RemoveProjectile(nil, 40)
actions.lupsProjectiles_RemoveProjectile(nil, 41)
assert(not next(effects))
trails:Shutdown()
assert(not next(actions))
print("LUPS flame, shockwave and projectile tests passed")
