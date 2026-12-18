function widget:GetInfo()
  return {
    name      = "gui_transport_weight_limit",
    desc      = "Hilight's with unit transport can lift",
    author    = "nixtux",
    date      = "Apr 24, 2015",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

-------------------------------------------------------------------------------
-------------------------------------------------------------------------------
local CMD_LOAD_UNITS = CMD.LOAD_UNITS
local transports = {}
local circles, circleCount = {}, 0

function widget:Initialize()
    for id = 1, #UnitDefs do
        local def = UnitDefs[id]
        if def.transportSize and def.transportSize > 0 then
            transports[id] = def
        end
    end
end

function widget:GameFrame(n)
    if n % 2 == 0 then return end
    circleCount = 0
    local _, command = Spring.GetActiveCommand()
    if command ~= CMD_LOAD_UNITS then return end

    -- Show capacity for exactly one transport, even in a mixed selection.
    local transportID, transport
    local selected = Spring.GetSelectedUnits()
    for i = 1, #selected do
        local def = transports[Spring.GetUnitDefID(selected[i])]
        if def then
            if transportID then return end
            transportID, transport = selected[i], def
        end
    end
    if not transportID then return end

    local passengers = Spring.GetUnitIsTransporting(transportID)
    if not passengers or #passengers >= transport.transportCapacity then return end

    local maxMass, maxSize = transport.transportMass, transport.transportSize
    local visible = Spring.GetVisibleUnits(-1, nil, false)
    if not visible then return end
    for i = 1, #visible do
        local unitID = visible[i]
        local def = UnitDefs[Spring.GetUnitDefID(unitID)]
        if unitID ~= transportID and def and not def.cantBeTransported
                and def.mass <= maxMass and def.xsize / 2 <= maxSize then
            local x, y, z = Spring.GetUnitBasePosition(unitID)
            if x then
                -- Reuse the circle storage across scans.
                circleCount = circleCount + 1
                local circle = circles[circleCount] or {}
                circle[1], circle[2], circle[3], circle[4] = x, y, z, def.xsize * 12
                circles[circleCount] = circle
            end
        end
    end
end

function widget:DrawWorldPreUnit()
    if circleCount == 0 then return end
    gl.LineWidth(6)
    gl.Color(0, 0.8, 0, 0.37)
    for i = 1, circleCount do
        local circle = circles[i]
        gl.DrawGroundCircle(circle[1], circle[2], circle[3], circle[4], 3)
    end
    gl.Color(1, 1, 1, 1)
    gl.LineWidth(1)
end
