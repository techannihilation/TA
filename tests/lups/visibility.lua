-- Run from the repository root with lua5.1 tests/lups/visibility.lua.
-- Exercise the scheduler and the real AirJet visibility code without OpenGL.
local frame, quality, calls = 0, 4, 0
local active, stunned, blocked = true, false, false
local inLos, icon, edge = true, false, 0
local function noop() end
local function handle() return 1 end
local env = setmetatable({
    WG = {}, widget = {}, Script = {}, GL = {},
    widgetHandler = {RemoveCallIn = noop, RegisterGlobal = noop, DeregisterGlobal = noop},
    gl = setmetatable({
        GetString = function() return "NVIDIA" end,
        CreateList = handle, CreateShader = handle, GetUniformLocation = handle,
    }, {__index = function() return noop end}),
    Spring = {
        Echo = noop,
        GetGameFrame = function() return frame end,
        GetFrameTimeOffset = function() return 0 end,
        GetViewGeometry = function() return 1600, 900, 0, 0 end,
        GetConfigInt = function(key, default) return key == "LupsPriority" and quality or default end,
        GetSpectatingState = function() return false, false end,
        GetLocalAllyTeamID = function() return 0 end,
        ValidUnitID = function(id) return id == 1 end,
        GetUnitRadius = function() return 10 end,
        GetUnitIsActive = function() return active end,
        GetUnitRulesParam = function() return blocked and 1 or 0 end,
        GetUnitIsStunned = function() return stunned end,
        IsUnitVisible = function(id, radius, noIconDraw)
            assert(id == 1)
            calls = calls + 1
            return inLos and not (noIconDraw and icon) and radius >= edge
        end,
    },
    VFS = {DirList = function() return {"lups/particleclasses/airjet.lua"} end},
    LoadConfig = function() return {} end,
}, {__index = _G})
local function load(path) return setfenv(assert(loadfile(path)), env)() end
local jet = load("lups/particleclasses/airjet.lua")
env.VFS.Include = function(path)
    if path == "lups/headers/general.lua" then return load(path) end
    if path == "lups/particleclasses/airjet.lua" then return jet end
end
load("lups/lups.lua")
env.widget:Initialize()
jet.DrawBatch = noop
local api, ids = env.WG.Lups, {}
local function add(length, priority, options)
    local opts = options or {onActive = true, noIconDraw = true}
    opts.unit, opts.length, opts.priority, opts.piecenum = 1, length, priority, 2
    local id = api.AddParticles("AirJet", opts)
    assert(id > 0)
    ids[#ids + 1] = id
end
local function check(flags, dirty, expectedCalls)
    calls, jet.batchDirty = 0, false
    env.widget:Update()
    local actual = ""
    for i, id in ipairs(ids) do
        actual = actual .. (api.GetParticles(id).visible and "1" or "0")
    end
    assert(actual == flags, "Expected " .. flags .. ", got " .. actual)
    assert(api.GetParticles(ids[1]).fxTable.visible == (flags:find("1") ~= nil))
    assert(jet.batchDirty == dirty, "Unexpected batch change for " .. flags)
    if expectedCalls then assert(calls == expectedCalls, "Unexpected sphere tests: " .. calls) end
end

-- The long jet is first. A visible group should start with the shortest.
add(40, 1)
add(20, 1)
add(30, 3)
add(30, 4)
check("1111", true, 1)
check("1111", false, 1)
local group = api.GetParticles(ids[1]).fxTable
edge = 35
check("1011", true, 3)
assert(not (group.batchState and group.batchState.visible))
check("1011", false, 2)
edge = 45
check("1000", true, 2)
edge = 55
check("0000", true, 1)
check("0000", false, 1)
edge, inLos = 0, false
check("0000", false, 1)
inLos, icon = true, true
check("0000", false, 1)
icon = false
check("1111", true, 2)
quality = 2
check("1100", true)
check("1100", false)
quality = 4
check("1111", true, 1)

-- Changing membership at the same group size must invalidate the bounds.
api.RemoveParticles(table.remove(ids, 1))
add(70, 1)
edge = 65
check("0001", true)
edge, active, frame = 0, false, frame + 15
check("0000", true, 0)

-- A mixed group falls back to the individual visibility policies.
add(30, 1, {noIconDraw = false})
add(30, 1, {noIconDraw = true})
add(30, 1, {onActive = true, alwaysVisible = true})
check("0000111", true)
icon = true
check("0000101", true)
check("0000101", false)
inLos = false
check("0000001", true)
stunned, frame = true, frame + 15
check("0000000", true, 0)
stunned, blocked, frame = false, true, frame + 15
check("0000000", false, 0)
blocked, active, inLos, frame = false, true, true, frame + 15
check("0000101", true)
icon = false
check("1111111", true)
assert(not (group.batchState and group.batchState.visible))
for i = 1, 3 do api.RemoveParticles(table.remove(ids)) end
assert(jet.batchDirty and group.batchState == nil)
check("1111", false, 1)
assert(group.batchState.visible)

-- Between simulation ticks only an unchanged view can reuse visibility.
local x, pitch, fov = 1, 0, 45
env.Spring.GetCameraPosition = function() return x, 20, 30 end
env.Spring.GetCameraRotation = function() return pitch, 0, 0 end
env.Spring.GetCameraFOV = function() return fov, 80 end
check("1111", false, 1)
check("1111", false, 0)
x, edge = 2, 65
check("0001", true)
pitch, edge = 1, 0
check("1111", true)
fov = 35
check("1111", false, 1)
frame = frame + 1
check("1111", false, 1)
quality = 2
check("1001", true)
quality = 4
check("1111", true)
add(40, 1)
check("11111", true)
api.RemoveParticles(table.remove(ids))
check("1111", false, 1)

-- Legacy rendering still tests individual jets without setting batch flags.
jet.DrawBatch, edge, x = nil, 65, 3
check("0001", false)
env.widget:Shutdown()
print("LUPS AirJet group visibility passed")
