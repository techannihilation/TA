-- Run the real LUPS scheduler with instrumented render passes.
local frame, fps, settings = 30000, 30, {LupsPriority = 5}
local draws, warps, copies, releases = 0, 0, 0, 0
local function noop() end
local function effect(name, mixed)
    local class = {
        GetInfo = function() return {name = name, distortion = true} end,
        BeginDrawDistortion = noop, EndDrawDistortion = noop,
        DrawDistortion = function() warps = warps + 1 end,
        Destroy = noop,
    }
    class.Create = function(opts)
        opts.layer, opts.alwaysVisible, opts.dieGameFrame = 1, true, math.huge
        return setmetatable(opts, {__index = class})
    end
    if mixed then
        class.BeginDraw, class.EndDraw = noop, noop
        class.Draw = function() draws = draws + 1 end
    end
    return class
end

local function start(supported)
    local classes = {
        post = {
            GetInfo = function() return {name = "PostDistortion"} end,
            Initialize = function() return supported end,
            BeginDraw = function() copies = copies + 1 end, EndDraw = noop,
            ReleaseDistortionTargets = function() releases = releases + 1 end,
        },
        jet = effect("Jet", true),
        wave = effect("Wave", false),
    }
    local env = setmetatable({
        WG = {}, widget = {}, Script = {}, GL = {},
        widgetHandler = {RemoveCallIn = noop, RegisterGlobal = noop, DeregisterGlobal = noop},
        gl = setmetatable({
            GetString = function() return "NVIDIA" end,
            ActiveFBO = function(_, draw) draw() end,
        }, {__index = function() return noop end}),
        Spring = {
            GetGameFrame = function() return frame end,
            GetFrameTimeOffset = function() return 0 end,
            GetViewGeometry = function() return 1600, 900, 0, 0 end,
            GetConfigInt = function(key, default) return settings[key] or default end,
            GetFPS = function() return fps end,
            GetSpectatingState = function() return false, false end,
            GetLocalAllyTeamID = function() return 0 end,
            Echo = noop,
        },
        VFS = {DirList = function() return {"post", "jet", "wave"} end},
        LoadConfig = function() return {} end,
    }, {__index = _G})
    local function load(path) return setfenv(assert(loadfile(path)), env)() end
    env.VFS.Include = function(path)
        if path == "lups/headers/general.lua" then return load(path) end
        return classes[path]
    end
    load("lups/lups.lua")
    env.widget:Initialize()
    return env.widget, env.WG.Lups
end

local widget, api = start(true)
assert(api.GetQuality() == 4 and api.DistortionsEnabled())
local jet = api.AddParticles("Jet", {priority = 1})
local wave = api.AddParticles("Wave", {priority = 2})
local delayed = api.AddParticles("Jet", {priority = 1, delay = 40})
local function render()
    widget:Update()
    widget:DrawWorldPreUnit()
    widget:DrawWorld()
end
render()
assert(draws == 1 and warps == 2 and copies == 1)
assert(not api.GetParticles(delayed), "Reloading mid-game must preserve delays")
for level = 1, 3 do
    settings.LupsPriority = level
    render()
    assert(not api.DistortionsEnabled() and not api.IsEffectEnabled("Wave", {priority = 1}))
    assert(api.AddParticles("Wave", {priority = 1}) == -1)
    assert(draws == level + 1 and warps == 2 and copies == 1)
end
assert(releases == 1)
assert(api.GetParticles(jet) and api.GetParticles(wave))
frame = frame + 40
settings.LupsPriority = 4
render()
assert(api.GetParticles(delayed) and draws == 6 and warps == 5 and copies == 2)
local total, _, stats = api.GetStats()
assert(total == 3 and stats.Jet[1] == 2 and stats.Wave[1] == 1)
api.RemoveParticles(delayed)
api.RemoveParticles(wave)

settings.DynamicLups = 1
local function sample(value, expected)
    fps = value
    for i = 1, 10 do
        frame = frame + 140
        widget:Update()
    end
    assert(api.GetQuality() == expected and releases == 1)
end
sample(30, 1)
sample(35, 2)
sample(40, 3)
sample(45, 4)
assert(api.GetErrorLog() == "")
widget:Shutdown()

widget, api = start(false)
assert(not api.DistortionsEnabled())
assert(api.AddParticles("Jet", {}) > 0 and api.AddParticles("Wave", {}) == -1)
render()
assert(draws == 7 and warps == 5 and copies == 2)
widget:Shutdown()
print("LUPS quality, rendering and adaptive settings passed")
