-- Run with lua5.1 tests/lups/nano.lua from the game root.
local units, active, pieces = {}, {}, {}
for id = 1, 3001 do units[id] = id end
local prefs = {LupsNanoEffect = 1, NanoBeamAmount = 3}
local reads, beams = 0, {}
local handles = setmetatable({}, {__mode = "k"})
local function one() return 1 end
local lups = {
    AddParticles = function(class, options)
        assert(options.fxtype == class)
        beams[#beams + 1] = options
        -- A collectible stand-in for an ID owned by LUPS.
        local handle = {}
        handles[handle] = true
        return handle
    end,
}
local env = setmetatable({
    gadget = {}, gadgetHandler = {IsSyncedCode = function() return false end},
    GG = {}, SYNCED = {}, UnitDefs = {[1] = {isBuilder = true, buildSpeed = 220}, [2] = {}},
    VFS = {Include = function() return {[1] = {"beam"}} end},
    Spring = {
        GetConfigInt = function(key, fallback) return prefs[key] or fallback end,
        GetGameFrame = one, GetAllUnits = function() return units end,
        GetUnitDefID = function(id)
            reads = reads + 1
            return id == 3001 and 2 or 1
        end,
        GetUnitCurrentBuildPower = function(id) return active[id] or 0 end,
        Utilities = {GetUnitNanoTarget = function() return "building", 3001, false end},
        GetSpectatingState = function() return false, false end,
        ValidUnitID = function() return true end, IsUnitIcon = function() return false end,
        GetUnitTeam = one, GetUnitAllyTeam = one, GetMyAllyTeamID = one, GetUnitRadius = one,
        GetTeamColor = function() return 0.1, 0.2, 0.3 end,
        GetUnitNanoPieces = function(id) return pieces[id] end,
        GetUnitPieceMap = function() return {beam = 10} end,
        GetFactoryCommands = function() return {{tag = 11}} end,
    },
}, {__index = _G})
setfenv(assert(loadfile("luarules/gadgets/lups_nano_spray.lua")), env)()
local gadget = env.gadget
local function run(first, last)
    reads, beams = 0, {}
    for frame = first, last or first do gadget:GameFrame(frame) end
end

gadget:UnitFinished(29, 1)
gadget:Update()
run(1)
assert(reads == 0 and #beams == 0)
env.GG.Lups = lups
gadget:Update()
for i = 1, 3001 do gadget:UnitFinished(i, i == 3001 and 2 or 1) end
run(1, 30)
assert(reads == 3000, "Each idle builder should be visited once every 30 frames")

active[29], active[59], active[89] = 1, 1, 1
pieces[29], pieces[59], pieces[89] = {4, 7}, {8}, {9}
run(31)
assert(#beams == 3 and beams[1].unitID == 29 and beams[3].unitID == 59)
assert(beams[1].fxtype == "nanolasers" and beams[2].nanopiece == 7)
assert(math.abs(beams[1].count - 6) < 0.001 and beams[1].cmdTag == 11)

prefs.LupsNanoEffect, prefs.NanoBeamAmount = 2, 8
gadget:Update()
run(32, 61)
assert(reads == 3000 and #beams == 4 and beams[1].fxtype == "nanoparticles")
prefs.LupsNanoEffect = 3
gadget:Update()
run(62, 91)
assert(reads == 0 and #beams == 0)

prefs.LupsNanoEffect, prefs.NanoBeamAmount = 1, 3
gadget:Update()
env.SYNCED.terraformPreviewTasks = {{state = "working", unitID = 119, anchorX = 2, nanoY = 3, anchorZ = 4}}
run(121)
assert(#beams == 3 and beams[1].terraform and beams[1].nanopiece == 10)
assert(beams[1].targetpos[2] == 3 and beams[3].unitID == 29)
collectgarbage("collect")
assert(next(handles) == nil, "The gadget must not retain old effect IDs")

env.SYNCED.terraformPreviewTasks = nil
gadget:UnitDestroyed(29, 1)
gadget:UnitDestroyed(29, 1)
gadget:UnitDestroyed(2999, 1) -- Moved into 29's slot.
gadget:UnitDestroyed(3001, 2)
run(122, 151)
assert(reads == 2998 and #beams == 2)
gadget:UnitFinished(29, 1)
run(152, 181)
assert(reads == 2999 and #beams == 2, "Do not split multi-piece emitters at the beam limit")
print("Nano spray tests passed")
