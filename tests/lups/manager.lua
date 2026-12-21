-- Run from the repository root with lua5.1 tests/lups/manager.lua.
-- Stratus has five Standard jets and six High jets. Meteor keeps one at Basic.
UnitDefNames = {armstratus = {id = 1}, gok_meteor = {id = 2}}
local definitions = {[11] = 1, [12] = 1, [13] = 2}
local visible, building = {11, 12, 13}, {[12] = true}
local quality, frame, fullView = 4, 0, false
local live, byPiece, messages = {}, {}, {}
local created, count, scans = 0, 0, 0
local lups = {
    GetQuality = function() return quality end,
    IsEffectEnabled = function(class, options)
        assert(class == "AirJet")
        return options.priority <= quality
    end,
    AddParticles = function(class, options)
        local key = options.unit .. "/" .. options.piece
        assert(not byPiece[key], "Duplicate emitter " .. key)
        assert(not building[options.unit], "Emitter attached to an unfinished unit")
        assert(options.priority <= quality)
        created, count = created + 1, count + 1
        live[created], byPiece[key] = key, created
        return created
    end,
    RemoveParticles = function(id)
        local key = assert(live[id], "Invalid or already removed emitter")
        live[id], byPiece[key] = nil, nil
        count = count - 1
    end,
}
Spring = {
    GetGameFrame = function() return frame end,
    GetMyPlayerID = function() return 7 end,
    GetSpectatingState = function() return fullView, fullView end,
    GetUnitDefID = function(id) return definitions[id] end,
    GetUnitIsBeingBuilt = function(id) return building[id] end,
    GetAllUnits = function() scans = scans + 1 return visible end,
    SendLuaRulesMsg = function(msg) messages[#messages + 1] = msg end,
}
VFS = {Include = function(path) return dofile((path:gsub("^LuaRules/", "luarules/"))) end}
function include(path) return dofile("luaui/" .. path) end
WG = {}
widgetHandler = {
    EnableWidget = function(_, name) assert(name == "Lups") WG.Lups = lups end,
    DisableWidget = function(_, name) assert(name == "Lups") WG.Lups = nil end,
}
local function start()
    widget = {}
    dofile("luaui/widgets/gfx_lups_manager.lua")
    widget:Update()
    widget:Update()
end

start()
assert(count == 12 and scans == 1 and #messages == 0)
frame = 1
widget:Update()
widget:UnitEnteredLos(11)
widget:UnitFinished(11, 1)
widget:UnitEnteredLos(12)
assert(created == 12)
building[12] = false
widget:UnitFinished(12, 1)
widget:UnitEnteredLos(12)
assert(count == 23 and created == 23)

local meteor = assert(byPiece["13/light"])
quality = 2
widget:Update()
assert(count == 1 and byPiece["13/light"] == meteor)
quality = 3
widget:Update()
assert(count == 11 and byPiece["13/light"] == meteor)
local jet = assert(byPiece["11/engine"])
quality = 4
widget:Update()
assert(count == 23 and byPiece["11/engine"] == jet and created == 45)
widget:PlayerChanged(8)
widget:Update()
assert(scans == 1 and created == 45, "Quality and remote player changes must not rescan units")

widget:UnitLeftLos(11)
widget:UnitDestroyed(11)
assert(count == 12)
visible, fullView = {11, 13}, true
widget:PlayerChanged(7)
widget:Update()
widget:UnitLeftLos(11)
assert(scans == 2 and count == 12 and byPiece["11/engine"] and not byPiece["12/engine"])
widget:Shutdown()
assert(count == 0 and not WG.Lups)
start()
assert(count == 12 and scans == 3)
widget:UnitDestroyed(11)
assert(count == 1 and byPiece["13/light"])
widget:Shutdown()
assert(not next(live) and not next(byPiece))
assert(table.concat(messages, ",") == "lups running,lups shutdown,lups running,lups shutdown")
print("LUPS manager lifecycle passed")
