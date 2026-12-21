-- Run with lua5.1 tests/lups/napalm.lua from the game root.
local actions, watched, calls = {}, {}, {}
local high, forwarded = false, 0
local function loadGadget(synced)
    local env = setmetatable({
        gadget = {},
        gadgetHandler = {
            IsSyncedCode = function() return synced end,
            AddSyncAction = function(_, name, fn) actions[name] = fn end,
            RemoveSyncAction = function(_, name) actions[name] = nil end,
        },
        Script = {SetWatchExplosion = function(id, watch) watched[id] = watch end},
        WeaponDefNames = {
            corhurc_coradvbomb = {id = 10},
            tllbomber_tllbomb = {id = 20},
            armcom_teleport_blue = {id = 30},
            unrelated = {id = 40},
        },
        SendToUnsynced = function(key, ...)
            forwarded = forwarded + 1
            actions[key](key, ...)
        end,
        GG = {Lups = {
            DistortionsEnabled = function() return high end,
            AddParticles = function(class, options)
                calls[#calls + 1] = {
                    class = class, pos = options.pos, texture = options.texture,
                    life = options.life, priority = options.priority,
                }
            end,
        }},
        Spring = {GetMyPlayerID = function() return 7 end},
    }, {__index = _G})
    setfenv(assert(loadfile("luarules/gadgets/lups_napalm_and_more.lua")), env)()
    return env.gadget
end

local client = loadGadget(false)
client:Initialize()
local synced = loadGadget(true)
assert(watched[10] and watched[20] and watched[30] and not watched[40])
assert(not synced.GameFrame and not actions.napalm_GameFrame)
for i = 1, 10000 do
    assert(synced:Explosion(40, i, 0, 0) == false)
end
assert(forwarded == 0, "Explosions watched by other gadgets must stay local")

local function salvo(heat)
    calls = {}
    synced:Explosion(10, 1, 2, 3)
    synced:Explosion(30, 4, 5, 6)
    synced:Explosion(20, 7, 8, 9)
    assert(#calls == (heat and 5 or 2), "All weapon types should emit in the same frame")
    local fire, gas = calls[1], calls[heat and 4 or 2]
    assert(fire.class == "SimpleParticles2" and fire.texture == "bitmaps/GPL/flame.png")
    assert(gas.class == "SimpleParticles2" and gas.texture == "bitmaps/mustard.png")
    assert(fire.priority == 2 and gas.priority == 2 and fire.pos[1] == 1 and gas.pos[3] == 9)
    if heat then
        assert(calls[2].class == "JitterParticles2" and calls[2].life == 140)
        assert(calls[3].class == "JitterParticles2" and calls[3].life == 1 and calls[3].pos[2] == 5)
        assert(calls[5].class == "JitterParticles2" and calls[5].life == 140)
    end
end

high = true
synced:RecvLuaMsg("lups running", 8)
salvo(false)
synced:RecvLuaMsg("lups running", 7)
salvo(true)
high = false
salvo(false)
high = true
synced:RecvLuaMsg("lups shutdown", 7)
salvo(false)
client:Shutdown()
assert(next(actions) == nil)
print("Napalm and distortion tests passed")
