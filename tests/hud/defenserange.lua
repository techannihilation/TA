-- Run with lua5.1 tests/hud/defenserange.lua from the game root.
local function noop() end
local units, ids, globals = {}, {}, {}
for id = 1, 100 do units[id], ids[id] = 1, id end
local seconds, builds, deletes, loops, draws, heightReads = 0, 0, 0, 0, 0, 0
local hidden, inLos, rightEdge = false, false, 200
local env = setmetatable({
    WG = {}, GL = {}, widget = {}, Game = {modShortName="TA", modName="Tech Annihilation", armorTypes={default=0}},
    include = function() return dofile("luaui/configs/defensive_range_defs.lua") end,
    UnitDefs = {
        {name="armllt", weapons={{weaponDef=1}}},
        {name="armrl", weapons={{weaponDef=1}}},
        {name="armmds", weapons={{weaponDef=1}}},
        {name="other", weapons={{weaponDef=1}}},
    },
    WeaponDefs = {{range=300, coverageRange=700, heightMod=1, damages={[0]=100}, salvoSize=1, reload=1}},
    widgetHandler = {
        GetViewSizes = noop,
        RegisterGlobal = function(_, k, v) globals[k] = v end,
        DeregisterGlobal = function(_, k) globals[k] = nil end,
    },
    Spring = {
        GetLocalTeamID = noop, GetFPS = noop,
        GetAllUnits = function() return ids end,
        GetMyAllyTeamID = function() return 0 end,
        GetUnitAllyTeam = function() return 1 end,
        GetUnitDefID = function(id) return units[id] end,
        GetUnitPosition = function(id) return id, 0, 0 end,
        GetGroundHeight = function() heightReads = heightReads + 1 return 0 end,
        GetGameSeconds = function() return seconds end,
        GetPositionLosState = function() return false, inLos end,
        IsGUIHidden = function() return hidden end,
        IsSphereInView = function(x) return x <= rightEdge end,
    },
    gl = {
        Color = function(_, _, _, alpha) assert(alpha > 0, "invisible ring on first activation") end,
        DepthTest = noop, LineWidth = noop, Vertex = noop,
        CreateList = function(fn)
            builds, loops = builds+1, 0
            fn()
            return builds
        end,
        BeginEnd = function(_, fn, verts)
            loops = loops+1
            fn(verts)
        end,
        DeleteList = function(id) assert(id == builds) deletes = deletes+1 end,
        CallList = function(id) assert(id == builds and deletes < builds) draws = draws+1 end,
    },
}, {__index=_G})
setfenv(assert(loadfile("luaui/widgets/gui_defenserange.lua")), env)()
local widget = env.widget
local function render(time)
    seconds = time
    widget:Update()
    widget:DrawWorld()
end
widget:Initialize()
globals.DrawManager_defense_range(false, 60, false)
assert(builds == 0, "loading a batch must not compile individual lists")
assert(heightReads == 100*(1+2*40), "single-purpose towers should only sample one ring")
render(0.3)
assert(builds == 1 and loops == 100 and draws == 1)
render(0.6)
assert(builds == 1 and draws == 2, "stationary view rebuilt unchanged geometry")

units[101], units[102], units[103] = 2, 3, 4
widget:UnitCreated(101, 2)
widget:UnitCreated(102, 3)
widget:UnitEnteredLos(103)
render(0.7)
assert(builds == 1, "hidden allied and unsupported towers must not rebuild the list")
local flags = env.WG.defrange.enabled
flags.ally.air, flags.ally.nuke = true, true
render(0.9)
assert(builds == 2 and loops == 102 and deletes == 1)
rightEdge = 90
render(1.2)
assert(builds == 3 and loops == 90, "camera culling did not update")
globals.SetOpacity_Defense_Range(0.5)
render(1.3)
assert(builds == 4, "opacity changes should invalidate the list")

for id = 1, 80 do units[id] = nil end
render(2)
assert(builds == 4 and loops == 90, "lost unseen defenses")
inLos, hidden = true, true
render(3)
assert(builds == 4, "compiled a hidden overlay")
hidden = false
render(3.1)
assert(builds == 5 and loops == 10, "mass removal must compile exactly once")
flags.enemy.ground = false
render(3.4)
assert(deletes == builds and builds == 5, "empty views must not keep or compile a list")
rightEdge = 200
render(3.7)
assert(loops == 2 and builds == 6)
widget:Shutdown()
assert(deletes == builds and not env.WG.defrange and not next(globals))
print("Defense range batching and visibility passed")
