--------------------------------------------------------------------------------
function widget:GetInfo()
    return {
        name      = "Anti Ranges (TechA)",
        desc      = "Show anti-nuke coverage and stockpile status (/antiranges_fade)",
        author    = "[teh]decay, Floris",
        date      = "25 january 2015",
        license   = "GNU GPL, v2 or later",
        version   = 7,
        layer     = 5,
        enabled   = true  --  loaded by default?
    }
end

-- project page on github: https://github.com/jamerlan/gui_mobile_anti_defence_range

--Changelog
-- v2 [teh]decay:  Add water antinukes
-- v3 Floris:  added normal anti, changed widget name, optional glow, optional fadeout on closeup, changed line thickness and opacity, empty anti uses different color
-- v5 Nixtux: Minor performace change, Update for techa anti list (added jools check if stockpilenumber is nil change)
-- v6 Nixtux: More performance work in some cases it's 50% cheaper than original BA version
--------------------------------------------------------------------------------
-- Console commands
--------------------------------------------------------------------------------

--/antiranges_fade		-- toggles hiding of ranges when zoomed in

--------------------------------------------------------------------------------
-- Options
--------------------------------------------------------------------------------

local opacityMultiplier			= 0.85
local multiStockpileColor		= {1,1,0}
local filledStockpileColor		= {1,0.73,0}
local plentyStockpileColor		= {0.2,0.85,0.66}
local emptyStockpileColor		= {1,0.28,0}
local enemyStockpileColor		= {0.7,0.7,0.7}
local fadeOnCloseup        		= true
local fadeStartDistance			= 3300

--------------------------------------------------------------------------------
-- Recoil picks the stockpiled interceptor irrespective of its weapon slot.
-- TechA uses masks 1 and 4 for strategic missiles, and 16 for MDS.
local antiNukes = {}
for defID, def in pairs(UnitDefs) do
    local weapon = WeaponDefs[def.stockpileWeaponDef]
    if weapon and (weapon.interceptor == 1 or weapon.interceptor == 4) then
        antiNukes[defID] = {coverageRange = weapon.coverageRange, mobile = not def.isImmobile}
    end
end

local antiToDraw = {}
local allyTeam, fullView
local highPing = false
local getPosition = Spring.GetUnitPosition
local isSphereInView = Spring.IsSphereInView
local glColor = gl.Color
local glLineWidth = gl.LineWidth
local glDrawGroundCircle = gl.DrawGroundCircle

local function stockpileColor(count)
    if not count then return enemyStockpileColor end
    if count == 0 then return emptyStockpileColor end
    if count == 1 then return filledStockpileColor end
    if count < 6 then return multiStockpileColor end
    return plentyStockpileColor
end

local function track(id, defID)
    local anti = antiNukes[defID]
    if not anti then
        if antiToDraw[id] then antiToDraw[id] = nil end
        return
    end
    local x, y, z = getPosition(id)
    if not x then
        antiToDraw[id] = nil
        return
    end
    antiToDraw[id] = {
        x = x, y = y, z = z,
        defID = defID, mobile = anti.mobile, inLos = true,
        coverageRange = anti.coverageRange,
        circleColor = stockpileColor(Spring.GetUnitStockpile(id)),
    }
end

function widget:UnitCreated(id, defID)
    track(id, defID)
end

widget.UnitGiven = widget.UnitCreated

function widget:UnitDestroyed(id)
    if antiToDraw[id] then antiToDraw[id] = nil end
end

function widget:UnitEnteredLos(id)
    if not fullView then track(id, Spring.GetUnitDefID(id)) end
end

function widget:UnitLeftLos(id)
    local anti = antiToDraw[id]
    if anti and not fullView then
        -- Keep only the last sighting. Radar cannot update this position.
        anti.inLos = false
        anti.circleColor = enemyStockpileColor
    end
end

widget.UnitTaken = widget.UnitLeftLos

function widget:StockpileChanged(id, defID, team, weaponNum, oldCount, count)
    local anti = antiToDraw[id]
    if anti and anti.inLos then anti.circleColor = stockpileColor(count) end
end

function widget:GameFrame(frame)
    local check = frame % 15 == 0
    for id, anti in pairs(antiToDraw) do
        if not anti.inLos then
            if check then
                local _, visible = Spring.GetPositionLosState(anti.x, anti.y, anti.z)
                if visible then antiToDraw[id] = nil end
            end
        elseif check and Spring.GetUnitDefID(id) ~= anti.defID then
            -- UnitDestroyed only reaches allies and full-view spectators.
            antiToDraw[id] = nil
        else
            if anti.mobile then
                local x, y, z = getPosition(id)
                if x then
                    anti.x, anti.y, anti.z = x, y, z
                else
                    antiToDraw[id] = nil
                end
            end
            -- Direct SetUnitStockpile calls bypass StockpileChanged.
            if check then anti.circleColor = stockpileColor(Spring.GetUnitStockpile(id)) end
        end
    end
end

function widget:DrawWorldPreUnit()
    if highPing or not next(antiToDraw) or Spring.IsGUIHidden() then return end
    local cx, cy, cz = Spring.GetCameraPosition()
    local drawing = false
    for _, anti in pairs(antiToDraw) do
        local x, y, z = anti.x, anti.y, anti.z
        if isSphereInView(x, y, z, anti.coverageRange) then
            local dx, dy, dz = cx - x, cy - y, cz - z
            local distance = math.sqrt(dx*dx + dy*dy + dz*dz)
            if not fadeOnCloseup or distance > fadeStartDistance then
                if not drawing then
                    gl.DepthTest(true)
                    drawing = true
                end
                local fade = fadeOnCloseup and math.min(1, (distance - fadeStartDistance) / 1800) or 1
                local color = anti.circleColor
                glColor(color[1], color[2], color[3], 0.5 * opacityMultiplier * fade)
                glLineWidth(3 - math.min(2, distance / fadeStartDistance))
                glDrawGroundCircle(x, y, z, anti.coverageRange, 64)
            end
        end
    end
    if drawing then
        glLineWidth(1)
        glColor(1, 1, 1, 1)
        gl.DepthTest(false)
    end
end

function widget:PlayerChanged()
    local _, full = Spring.GetSpectatingState()
    local ally = Spring.GetMyAllyTeamID()
    if ally == allyTeam and full == fullView then return end
    allyTeam, fullView = ally, full
    antiToDraw = {}
    for _, team in ipairs(Spring.GetTeamList()) do
        for defID, ids in pairs(Spring.GetTeamUnitsSorted(team)) do
            if antiNukes[defID] then
                -- Recoil's indices within each definition can be sparse.
                for _, id in pairs(ids) do
                    local state = Spring.GetUnitLosState(id, nil, true)
                    if fullView or (state and state % 2 == 1) then track(id, defID) end
                end
            end
        end
    end
end

local function drawStatus(_, _, ping)
    highPing = ping
end

function widget:Initialize()
    widgetHandler:RegisterGlobal('DrawManager_anti_ranges', drawStatus)
    self:PlayerChanged()
end

function widget:Shutdown()
    widgetHandler:DeregisterGlobal('DrawManager_anti_ranges')
end

function widget:GetConfigData()
    return {fadeOnCloseup = fadeOnCloseup}
end

function widget:SetConfigData(data)
    if data.fadeOnCloseup ~= nil then fadeOnCloseup = data.fadeOnCloseup end
end

function widget:TextCommand(command)
    if command == "antiranges_fade" then
        fadeOnCloseup = not fadeOnCloseup
        Spring.Echo("Anti Ranges:  Fade-out on closeup " .. (fadeOnCloseup and "enabled" or "disabled"))
    end
end
