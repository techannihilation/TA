function gadget:GetInfo()
  return {
    name      = "Teleport",
    desc      = "Teleport effect.",
    author    = "quantum, TheFatController, Nixtux",
    date      = "June 22, 2007",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

-------------------------------------------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------------------------------------------

if not Spring.GetModOptions().mo_comgate then
  return false
end

if not gadgetHandler:IsSyncedCode() or Spring.GetGameFrame() >= 140 then return false end

local commanders = VFS.Include("luarules/configs/comDefIDs.lua")
local hidden = {}

local function beamColor(team)
    local skill = 1
    for _, player in ipairs(Spring.GetPlayerList(team)) do
        local custom = select(11, Spring.GetPlayerInfo(player)) or {}
        local rating = tonumber(tostring(custom.skill):match("%d+%.?%d*"))
        skill = math.max(skill, rating or 1)
    end
    return skill >= 35 and 3 or skill >= 30 and 2 or 1
end

function gadget:UnitCreated(id, defID, team)
    if Spring.GetGameFrame() > 0 or not commanders[defID] then return end
    local teleport = Spring.GetCOBScriptID(id, "TeleportControl")
    if not teleport then return end
    local color = Spring.GetCOBScriptID(id, "Beamcolor")
    if color then Spring.CallCOBScript(id, color, 0, beamColor(team)) end
    hidden[id] = teleport
    Spring.SetUnitNoDraw(id, true)
end

function gadget:UnitDestroyed(id)
    hidden[id] = nil
end

function gadget:GameFrame(n)
    if n == 6 then
        for id, teleport in pairs(hidden) do Spring.CallCOBScript(id, teleport, 0) end
    elseif n >= 140 then
        gadgetHandler:RemoveGadget()
    end
end

function gadget:Shutdown()
    for id in pairs(hidden) do Spring.SetUnitNoDraw(id, false) end
end

function gadget:AllowCommand(id)
    return not hidden[id] or Spring.GetGameFrame() >= 140
end
