-- Snapshot team identities before defeated players become spectators.
local byCommander, icons = {}, {}
for _, side in ipairs(Spring.GetSideData()) do
    local def = UnitDefNames[side.startUnit]
    if def then byCommander[def.id] = side.sideName end
    icons[side.sideName] = "LuaUI/Images/" .. side.sideName .. ".png"
end

return function(id)
    local _,_,_,ai,side,ally = Spring.GetTeamInfo(id,false)
    local name
    if ai then
        local _,bot,_,short = Spring.GetAIInfo(id)
        name = bot and bot ~= "" and bot ~= "UNKNOWN" and bot or short
    else
        local players = {}
        for _,pid in ipairs(Spring.GetPlayerList(id)) do
            local player,_,spec = Spring.GetPlayerInfo(pid,false)
            if player and not spec then players[#players+1] = player end
        end
        name = table.concat(players,", ")
    end
    local faction = byCommander[Spring.GetTeamRulesParam(id,"startUnit")] or side
    return {
        id = id, ally = ally, icon = icons[faction],
        name = name and name ~= "" and name or "Team " .. id,
        color = {Spring.GetTeamColor(id)},
    }
end
