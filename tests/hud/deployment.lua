-- Run with lua5.1 tests/hud/deployment.lua from the game root.
local now, frame, fonts, removed = 0, 0, 0, false
local gadget, actions, labels = {}, {}, {}
local function noop() end
local function stub(t) return setmetatable(t, {__index = function() return noop end}) end
local function view() return 1280, 720 end
local function text(s, x, y) labels[s] = {x, y} end
local env = setmetatable({
    gadget = gadget, GL = {}, VFS = {}, Script = {LuaUI = noop},
    Game = {startPosType = 2, mapName = "Test_Map.smf"},
    gadgetHandler = {
        IsSyncedCode = function() return false end,
        AddSyncAction = function(_, name, fn) actions[name] = fn end,
        RemoveGadget = function() removed = true end,
    },
    Spring = {
        GetTimer = function() return now end,
        DiffTimers = function(a,b) return a-b end,
        GetGameFrame = function() return frame end,
        GetMyPlayerID = function() return 1 end,
        GetPlayerInfo = function() return "Player",true,false,0 end,
        GetModOptions = function() return {} end,
        GetTeamRulesParam = noop, Echo = noop, IsGUIHidden = noop, IsReplay = noop,
        GetConfigFloat = function(_, default) return default end,
        GetMouseState = function() return 0,0 end,
        GetViewGeometry = view,
    },
    gl = stub({
        GetViewSizes = view, Text = text,
        LoadFont = function()
            fonts = fonts+1
            return stub({
                Print = function(_, ...) text(...) end,
                GetTextWidth = function(_, s) return #s*0.55 end,
            })
        end,
        DeleteFont = function() fonts = fonts-1 end,
    }),
}, {__index = _G})
local function run(path) return setfenv(assert(loadfile(path)), env)() end
function env.VFS.Include() return run("luaui/widgets/Include/Classic.lua") end
run("luarules/gadgets/game_initial_spawn.lua")
gadget:Initialize()
local function setup(state, ready)
    labels = {}
    local handled, result = gadget:GameSetup(state, ready, {})
    assert(handled)
    gadget:DrawScreen()
    return result
end
actions.StartPointChosen(nil, 2)
assert(not setup("Choose start pos", false))
local button = assert(labels["Choose start point"])
gadget:MousePress(button[1], button[2], 1)
assert(not setup("Choose start pos", false), "another player's start point unlocked Ready")
actions.StartPointChosen(nil, 1)
assert(not setup("Choose start pos", false))
button = assert(labels.READY)
assert(not gadget:MousePress(0, 0, 1))
assert(gadget:MousePress(button[1], button[2], 1))
assert(setup("Waiting for players", false) and not labels.READY)
assert(setup("Starting in 6", true) and labels["GAME STARTING"] and labels["7"])
now = 6
assert(setup("Starting in 0", true) and labels["1"] and not labels["0"])
frame = 1
labels = {}
gadget:DrawScreen()
assert(removed and not next(labels) and fonts == 1)
gadget:Shutdown()
assert(fonts == 0)

-- A first load records the elapsed time. Only subsequent loads show an estimate.
local cache
env.addon, env.SG, env.require = {}, {}, noop
env.table = {save = function(data) cache = data end}
function env.VFS.FileExists() return cache ~= nil end
function env.VFS.Include() return cache end
run("luaintro/addons/loadprogress.lua")
assert(env.SG.GetLoadProgress() == -1)
now = now+8
env.addon.Shutdown()
assert(cache[env.Game.mapName] == 8)
run("luaintro/addons/loadprogress.lua")
env.addon = {}
run("luaintro/addons/main.lua")
env.addon.LoadProgress("[PathManager::InitNodeLayersThreaded] using 8 threads")
now = now+4
env.addon.DrawLoadScreen()
assert(labels["Test Map"] and labels["Calculating movement paths"] and labels["50%"])
now = now+5
labels = {}
env.addon.DrawLoadScreen()
assert(labels["99%"] and not labels["100%"])
env.addon.Shutdown()
assert(fonts == 0)
print("Classic Ready, countdown and loading estimates passed")
