function widget:GetInfo()
  return {
    name      = "MDS Range Rings",
    desc      = "Show missile defense coverage for selected allied MDS units",
    author    = "Original - CarRepairer, Revamped - Regret, This Version - Niobium",
    date      = "04/05/2012",
    license   = "Public Domain",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

local ringsDefs = {
    [UnitDefNames.armmds.id] = true,
    [UnitDefNames.cormds.id] = true,
    [UnitDefNames.tllmds.id] = true,
    [UnitDefNames.talon_mds.id] = true,
    [UnitDefNames.gok_mds.id] = true,
    [UnitDefNames.rumad_mds.id] = true,
}

local ringedUnits = {}
local radius = 1000
local allyTeam

function widget:SelectionChanged()
    ringedUnits = {}
    for defID, ids in pairs(Spring.GetSelectedUnitsSorted()) do
        if ringsDefs[defID] then
            for _, id in pairs(ids) do
                if Spring.IsUnitAllied(id) then ringedUnits[id] = true end
            end
        end
    end
end

function widget:PlayerChanged()
    local ally = Spring.GetMyAllyTeamID()
    if ally == allyTeam then return end
    allyTeam = ally
    self:SelectionChanged()
end

widget.Initialize = widget.PlayerChanged

function widget:UnitDestroyed(id)
    if ringedUnits[id] then ringedUnits[id] = nil end
end

widget.UnitTaken = widget.UnitDestroyed

function widget:DrawWorld()
    local drawing = false
    for id in pairs(ringedUnits) do
        local x, y, z = Spring.GetUnitPosition(id)
        if not x then
            ringedUnits[id] = nil
        elseif Spring.IsSphereInView(x, y, z, radius) then
            if not drawing then
                gl.Color(1, 0.2, 0, 0.8)
                gl.LineWidth(1.5)
                drawing = true
            end
            gl.DrawGroundCircle(x, y, z, radius, 32)
        end
    end
    if drawing then
        gl.LineWidth(1)
        gl.Color(1, 1, 1, 1)
    end
end
