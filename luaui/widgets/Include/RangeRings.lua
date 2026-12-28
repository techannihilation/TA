-- Nano and manual-fire rings use the same visibility and opacity rules.
return function(widget, widgetHandler, ringsDefs, opacityName)
    local ringedUnits = {}
    local allyTeam, fullView
    local opacity = 0.5
    local getPosition = Spring.GetUnitPosition
    local isSphereInView = Spring.IsSphereInView
    local drawCircle = gl.DrawGroundCircle
    local color = gl.Color

    local function setOpacity(_, light)
        opacity = light
    end

    function widget:UnitCreated(id, defID)
        local ring = ringsDefs[defID]
        if ring or ringedUnits[id] then ringedUnits[id] = ring end
    end

    widget.UnitGiven = widget.UnitCreated

    function widget:UnitDestroyed(id)
        if ringedUnits[id] then ringedUnits[id] = nil end
    end

    widget.UnitTaken = widget.UnitDestroyed

    function widget:UnitEnteredLos(id)
        if not fullView then self:UnitCreated(id, Spring.GetUnitDefID(id)) end
    end

    -- A destroyed enemy's ID can later appear as an unidentified radar dot.
    function widget:UnitEnteredRadar(id)
        if ringedUnits[id] and not fullView then
            ringedUnits[id] = ringsDefs[Spring.GetUnitDefID(id)]
        end
    end

    -- Keep identified radar contacts. The two low bits are LOS and radar.
    function widget:UnitLeftLos(id)
        if ringedUnits[id] and not fullView then
            local state = Spring.GetUnitLosState(id, nil, true)
            if not state or state % 4 == 0 then ringedUnits[id] = nil end
        end
    end

    widget.UnitLeftRadar = widget.UnitLeftLos

    function widget:PlayerChanged()
        local _, full = Spring.GetSpectatingState()
        local ally = Spring.GetMyAllyTeamID()
        if full == fullView and ally == allyTeam then return end
        allyTeam, fullView = ally, full
        ringedUnits = {}
        for _, team in ipairs(Spring.GetTeamList()) do
            for defID, ids in pairs(Spring.GetTeamUnitsSorted(team)) do
                local ring = ringsDefs[defID]
                if ring then
                    for _, id in pairs(ids) do ringedUnits[id] = ring end
                end
            end
        end
    end

    function widget:Initialize()
        widgetHandler:RegisterGlobal(opacityName, setOpacity)
        self:PlayerChanged()
    end

    function widget:Shutdown()
        widgetHandler:DeregisterGlobal(opacityName)
    end

    function widget:GameOver()
        widgetHandler:RemoveWidget(self)
    end

    return function()
        local lastRing
        for id, ring in pairs(ringedUnits) do
            local x, y, z = getPosition(id)
            if not x then
                ringedUnits[id] = nil
            elseif isSphereInView(x, y, z, ring.radius) then
                if not lastRing then gl.LineWidth(1) end
                if ring ~= lastRing then
                    color(ring.r, ring.g, ring.b, opacity)
                    lastRing = ring
                end
                drawCircle(x, y, z, ring.radius, 24)
            end
        end
        if lastRing then color(1, 1, 1, 1) end
    end
end
