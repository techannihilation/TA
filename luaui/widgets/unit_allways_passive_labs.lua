function widget:GetInfo()
    return {
        name    = "Passive labs",
        desc    = "Set owned factories to Low Prio when enabled, built or received",
        author  = "nixtux",
        license = "GNU GPL, v2 or later",
        layer   = 0,
        enabled = false,
    }
end

local batch = VFS.Include("LuaUI/Widgets/Include/OrderBatch.lua")
local priority = VFS.Include("LuaRules/Configs/customcmds.lua", nil, VFS.GAME).BUILDER_PRIORITY
local myTeam, pending

function widget:PlayerChanged()
    local team
    if not Spring.IsReplay() and not Spring.GetSpectatingState() then
        team = Spring.GetMyTeamID()
    end
    if team == myTeam then return end
    myTeam, pending = team, nil
    if not team or WG.catchingUp then return end

    pending = {}
    -- Recoil numbers unit IDs across all groups, so each group can be sparse.
    for defID, ids in pairs(Spring.GetTeamUnitsSorted(team)) do
        local def = UnitDefs[defID]
        if def and def.isFactory then
            for _, id in pairs(ids) do pending[id] = true end
        end
    end
end

widget.Initialize = widget.PlayerChanged

function widget:UnitCreated(id, defID, team)
    if team ~= myTeam or WG.catchingUp or not UnitDefs[defID].isFactory then return end
    pending = pending or {}
    pending[id] = true
end

widget.UnitGiven = widget.UnitCreated

-- Wait until Builder Priority has installed the command and transfers are final.
-- Apply the default once so a player's later High Prio choice is preserved.
function widget:GameFramePost()
    if not pending then return end
    local work = pending
    pending = nil
    if WG.catchingUp or not myTeam then return end

    local ids = {}
    for id in pairs(work) do
        if Spring.GetUnitTeam(id) == myTeam and UnitDefs[Spring.GetUnitDefID(id)].isFactory
            and Spring.FindUnitCmdDesc(id, priority)
            and Spring.GetUnitRulesParam(id, "builderPriority") ~= 0 then
            ids[#ids + 1] = id
        end
    end
    if #ids > 0 then batch.same(ids, priority, {0}, 0) end
end
