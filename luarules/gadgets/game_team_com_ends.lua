--------------------------------------------------------------------------------
--  Team Com Ends
--  deathmode == "com"      ->  ally-team loses when its LAST commander dies
--  deathmode == "own_com"  ->  a team resigns when *its* last commander dies,
--                                even if allied commanders survive
--------------------------------------------------------------------------------

function gadget:GetInfo()
  return {
    name      = "Team Com Ends",
    desc      = "Commander-based resign logic (includes AI teammates, ignores Gaia)",
    author    = "KDR_11k, Floris",
    date      = "2025-06-09",
    license   = "Public domain",
    layer     = 1,
    enabled   = true,
  }
end


if not gadgetHandler:IsSyncedCode() then return false end

local mode = Spring.GetModOptions().deathmode
if mode ~= "com" and mode ~= "own_com" then return false end

local commanders = VFS.Include("luarules/configs/comDefIDs.lua")
local gaia = Spring.GetGaiaTeamID()
local owners, counts, pending = {}, {}, {}

-- UnitGiven is the committed half of a transfer. Recoil also emits UnitTaken.
-- Change the ledger immediately, then decide defeat once all replacements settle.
local function setOwner(id, team)
    local previous = owners[id]
    if previous == team then return end
    if previous then
        counts[previous] = counts[previous] - 1
        pending[previous] = true
    end
    owners[id] = team
    if team then counts[team] = (counts[team] or 0) + 1 end
end

function gadget:UnitCreated(id, defID, team)
    if commanders[defID] then
        if team == gaia then team = nil end
        setOwner(id, team)
    end
end

gadget.UnitGiven = gadget.UnitCreated

function gadget:UnitDestroyed(id)
    if owners[id] then setOwner(id, nil) end
end

-- The no-draw rule uses the same ownership boundary as the defeat rule.
function GG.IsLastCommander(id)
    local team = owners[id]
    if not team or counts[team] ~= 1 then return false end
    if mode == "own_com" then return true end
    for _, other in ipairs(Spring.GetTeamList(Spring.GetTeamAllyTeamID(team))) do
        if other ~= team and (counts[other] or 0) > 0 then return false end
    end
    return true
end

function gadget:Shutdown()
    GG.IsLastCommander = nil
end

function gadget:Initialize()
    for _, id in ipairs(Spring.GetAllUnits()) do
        self:UnitCreated(id, Spring.GetUnitDefID(id), Spring.GetUnitTeam(id))
    end
    if Spring.GetGameFrame() > 0 then
        for _, team in ipairs(Spring.GetTeamList()) do
            if team ~= gaia then pending[team] = true end
        end
    end
end

local function eliminate(team)
    if team ~= gaia and not select(3, Spring.GetTeamInfo(team, false)) then
        Spring.KillTeam(team)
    end
end

function gadget:GameFrame()
    if not next(pending) then return end
    local losses = pending
    pending = {}
    local affected = {}
    for team in pairs(losses) do
        if (counts[team] or 0) == 0 then
            if mode == "own_com" then eliminate(team) end
            affected[Spring.GetTeamAllyTeamID(team)] = true
        end
    end
    for ally in pairs(affected) do
        local teams = Spring.GetTeamList(ally)
        local any = false
        for _, team in ipairs(teams) do
            if (counts[team] or 0) > 0 then any = true break end
        end
        if not any then
            for _, team in ipairs(teams) do eliminate(team) end
        end
    end
end
