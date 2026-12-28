function widget:GetInfo()
    return {
        name    = "Comblast & Dgun Range",
        desc    = "Show commander death blast (red) and D-Gun range (yellow)",
        author  = "Bluestone, based on similar widgets by vbs, tfc, decay",
        license = "GPL v3 or later",
        layer   = 0,
        enabled = true,
    }
end

local ranges, commanders = {}, {}
local spectator, fullView, allyTeam
local tooHigh, behind = false, false
local darkOpacity, lightOpacity = 0.5, 0.8
local checkIn = 0

-- Weapon slots change with upgrades. The RUMAD Queen only has a death blast.
for defID, def in pairs(UnitDefs) do
    if def.customParams.iscommander then
        local explosion = WeaponDefNames[string.lower(def.deathExplosion)]
        local blast = explosion and explosion.damageAreaOfEffect or 0
        local dgun
        for _, slot in ipairs(def.weapons) do
            local weapon = WeaponDefs[slot.weaponDef]
            if weapon.type == "DGun" then
                dgun = weapon.range
                break
            end
        end
        if blast > 0 or dgun then
            ranges[defID] = {blast = blast, dgun = dgun, radius = math.max(blast, dgun or 0)}
        end
    end
end

local function track(id, defID)
    local range = ranges[defID]
    if not range then return end
    local enemy = Spring.GetUnitAllyTeam(id) ~= allyTeam
    if enemy and not fullView then
        local state = Spring.GetUnitLosState(id)
        if not (state and state.los) then
            commanders[id] = nil
            return
        end
    end
    commanders[id] = {range = range, enemy = enemy, opacity = 0, danger = 0}
end

function widget:UnitCreated(id, defID)
    track(id, defID)
end

widget.UnitGiven = widget.UnitCreated

function widget:UnitEnteredLos(id)
    if not fullView then track(id, Spring.GetUnitDefID(id)) end
end

function widget:UnitLeftLos(id)
    if not fullView then commanders[id] = nil end
end

function widget:UnitDestroyed(id)
    commanders[id] = nil
end

local function refreshView()
    spectator, fullView = Spring.GetSpectatingState()
    allyTeam = Spring.GetMyAllyTeamID()
    commanders = {}
    -- Recoil numbers unit IDs across all groups, so each group can be sparse.
    for _, team in ipairs(Spring.GetTeamList()) do
        for defID, ids in pairs(Spring.GetTeamUnitsSorted(team)) do
            if ranges[defID] then
                for _, id in pairs(ids) do track(id, defID) end
            end
        end
    end
    checkIn = 0
end

local function setOpacity(dark, light)
    darkOpacity, lightOpacity = dark, light
end

local function drawStatus(high, fps, lagging)
    tooHigh, behind = high, lagging
end

function widget:Initialize()
    widgetHandler:RegisterGlobal("SetOpacity_Comblast_DGun_Range", setOpacity)
    widgetHandler:RegisterGlobal("DrawManager_combblast", drawStatus)
    refreshView()
end

function widget:Shutdown()
    widgetHandler:DeregisterGlobal("SetOpacity_Comblast_DGun_Range")
    widgetHandler:DeregisterGlobal("DrawManager_combblast")
end

function widget:GameOver()
    widgetHandler:RemoveWidget(self)
end

-- Full intensity within one blast radius, fading to zero at twice the radius.
local function dangerOpacity(id, radius)
    if radius <= 0 then return 0 end
    local target = Spring.GetUnitNearestEnemy(id, 2 * radius, not fullView)
    if not target then return 0 end
    local x, y, z = Spring.GetUnitPosition(id)
    local tx, ty, tz = Spring.GetUnitPosition(target)
    if not x or not tx then return 0 end
    local distance = math.sqrt((x-tx)^2 + (y-ty)^2 + (z-tz)^2)
    return 0.8 * math.max(0, math.min(1, 2 - distance / radius))
end

function widget:Update(dt)
    local spec, full = Spring.GetSpectatingState()
    if spec ~= spectator or full ~= fullView or allyTeam ~= Spring.GetMyAllyTeamID() then
        refreshView()
    end
    if tooHigh or behind or Spring.IsGUIHidden() then return end

    -- Selection is immediate even while paused. Only proximity needs a search.
    checkIn = checkIn - dt
    local check = checkIn <= 0
    if check then checkIn = 0.15 end
    local fade = 1 - math.exp(-dt)
    for id, com in pairs(commanders) do
        if Spring.IsUnitSelected(id) or (com.enemy and not spectator) then
            com.opacity = 0.8
        else
            if check then com.danger = dangerOpacity(id, com.range.blast) end
            com.opacity = com.opacity + (com.danger - com.opacity) * fade
        end
    end
end

function widget:DrawWorldPreUnit()
    if tooHigh or behind or Spring.IsGUIHidden() then return end
    local drawing = false
    for id, com in pairs(commanders) do
        if com.opacity > 0.01 then
            local x, y, z = Spring.GetUnitViewPosition(id)
            local range = com.range
            if x and Spring.IsSphereInView(x, y, z, range.radius)
                and y <= Spring.GetGroundHeight(x, z) + 10 then
                if not drawing then
                    gl.DepthTest(true)
                    drawing = true
                end
                if range.dgun then
                    gl.Color(1, 0.8, 0, math.min(com.opacity, lightOpacity))
                    gl.DrawGroundCircle(x, y, z, range.dgun, 32)
                end
                if range.blast > 0 then
                    gl.Color(1, 0, 0, math.min(com.opacity, darkOpacity))
                    gl.DrawGroundCircle(x, y, z, range.blast, 32)
                end
            end
        end
    end
    if drawing then
        gl.Color(1, 1, 1, 1)
        gl.DepthTest(false)
    end
end
