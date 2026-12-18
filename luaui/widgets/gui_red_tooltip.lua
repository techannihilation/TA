function widget:GetInfo()
    return {
        name = "Red Tooltip",
        desc = "Classic unit, selection and command details",
        author = "Regret, [ur]uncle, TechA",
        license = "GNU GPL, v2 or later",
        layer = -100,
        enabled = true,
    }
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local floor, min, max = math.floor, math.min, math.max
local format = string.format
local color, rect, text = gl.Color, gl.Rect, ui.Text
local metal, energy = "LuaUI/Images/metal.png", "LuaUI/Images/energy.png"
local selected, summary
local scale, cachedKey, cachedIcon, panelData
local cache = {}
local elapsed, lastHover, oldIcons = 1, nil, WG.OtaIcons

local function number(n)
    n = n or 0
    if n >= 1000000 then return format("%.2fM", n / 1000000) end
    if n >= 10000 then return format("%.1fk", n / 1000) end
    return tostring(floor(n + 0.5))
end

local function rate(n)
    if n > 0 and n < 10 and n % 1 ~= 0 then return format("%.1f", n) end
    return number(n)
end

local function fit(label, x, y, size, room, opts)
    local w = ui.Width(label, size)
    if w > room then size = size * room / w end
    text(label, x, y, size, opts or "v")
end

local function image(texture, x, y, size)
    color(1, 1, 1, 1)
    gl.Texture(texture)
    gl.TexRect(x, y, x + size, y + size)
    gl.Texture(false)
end

local function resource(texture, x, y, value)
    image(texture, x - 3.5, y - 8.5, 17)
    fit(value, x + 13, y, 11.6, 70)
end

local function panel()
    local d = panelData
    gl.PushMatrix()
    gl.Scale(scale, scale, 1)
    ui.Panel(0, 0, 255, 74)
    if d.icon then
        ui.Button(6, 7, 65, 66)
        local pad = 2 * ui.iconFrame
        ui.IconRect(d.icon, 6 + pad, 7 + pad, 65 - pad, 66 - pad)
    end
    gl.BeginText()
    if d.lines then
        local x = d.icon and 73 or 8
        local step = min(14, 63 / #d.lines)
        local y = 37 + (#d.lines - 1) * step * 0.5
        for i = 1, #d.lines do
            color(i == 1 and ui.text or ui.muted)
            fit(d.lines[i], x, y, min(step, 12.5), 247 - x)
            y = y - step
        end
    else
        local x = d.icon and 73 or 8
        -- With health on the second row, keep the role in the heading.
        -- Give long roles their own line instead of shrinking the unit name.
        local titleEnd = d.owner and 241 - min(51, ui.Width(d.owner, 11.5)) or 247
        local role = d.hp and d.description
        local roleX = role and x + ui.Width(d.name, 14) + 6
        local stacked = role and roleX + ui.Width(role, 10.5) > titleEnd
        local titleY = stacked and 63 or 59
        color(ui.text)
        fit(d.name, x, titleY, 14, titleEnd - x)
        if d.owner then
            color(d.r, d.g, d.b, 1)
            fit(d.owner, 247, titleY, 11.5, 51, "rv")
        end
        color(ui.muted)
        if stacked then
            fit(role, x, 50, 11.5, 247 - x)
        elseif role then
            fit(role, roleX, titleY, 11.5, titleEnd - roleX)
        end
        if d.hp then
            local y = stacked and 37 or 42
            local barEnd = min(178, 240 - ui.Width(d.hp, 11))
            color(0.026, 0.044, 0.048, 1)
            rect(x, y - 2, barEnd, y + 3)
            color(d.fraction > 0.55 and ui.green or d.fraction > 0.25 and ui.accent or ui.red)
            rect(x, y - 2, x + (barEnd - x) * d.fraction, y + 3)
            color(ui.text)
            text(d.hp, 247, y, 11, "rv")
        else
            fit(d.description, x, 43, 11.8, 247 - x)
        end
        color(ui.muted)
        fit(d.detail, x, stacked and 24 or 27, 11.2, 247 - x)
        if d.m then
            local y = stacked and 10 or 12
            resource(metal, x, y, d.m)
            resource(energy, x + 88, y, d.e)
        end
    end
    gl.EndText()
    color(1, 1, 1, 1)
    gl.PopMatrix()
end

local function setPanel(d)
    local key = table.concat({d.name or "", d.owner or "", d.hp or "", d.detail or "",
        d.description or "", d.m or "", d.e or "", d.raw or "", d.team or ""}, "\n")
    if cachedKey == key and cachedIcon == d.icon then return end
    cachedKey, cachedIcon = key, d.icon
    if d.icon then gl.Texture(d.icon) gl.Texture(false) end
    panelData = d
    ui.Cache(cache, panel, 0, 0, math.ceil(255 * scale), math.ceil(74 * scale))
    panelData = nil
end

-- Cache the composition once per selection. Never traverse the whole army
-- to display a group total. Large selections use the per-type totals.
local function selectionSummary()
    local counts, types = Spring.GetSelectedUnitsCounts()
    local m, e, common, most = 0, 0, nil, 0
    for id, count in pairs(counts) do
        local def = UnitDefs[id]
        if def then
            m = m + count * def.metalCost
            e = e + count * def.energyCost
            if count > most then common, most = id, count end
        end
    end
    if not common then return end
    return {
        icon = ui.Icon(common),
        name = types == 1 and (#selected .. " x " .. UnitDefs[common].humanName) or (#selected .. " units"),
        description = types == 1 and UnitDefs[common].tooltip or (types .. " unit types"),
        detail = "Total cost    " .. number(m + e / 60),
        m = number(m), e = number(e),
    }
end

local function setHealth(d, hp, maximum)
    if hp and maximum and maximum > 0 then
        d.hp = number(hp) .. " / " .. number(maximum)
        d.fraction = max(0, min(hp / maximum, 1))
    end
end

local function output(make, use)
    return "\255\151\243\132+" .. rate(make) .. "  \255\255\132\116" .. (use > 0 and "-" .. rate(use) or "0")
end

local function unitPanel(id, defID)
    local def = UnitDefs[defID]
    local hp, maximum, _, _, built = Spring.GetUnitHealth(id)
    local team = Spring.GetUnitTeam(id)
    if not def or not team then return end
    local _, leader = Spring.GetTeamInfo(team, false)
    local r, g, b = Spring.GetTeamColor(team)
    local d = {
        icon = ui.Icon(defID), name = def.humanName, team = team,
        description = def.tooltip, owner = (leader and leader >= 0 and Spring.GetPlayerInfo(leader, false)) or ("Team " .. team),
        r = 0.2 + 0.8 * r, g = 0.2 + 0.8 * g, b = 0.2 + 0.8 * b,
    }
    setHealth(d, hp, maximum)
    local xp = Spring.GetUnitExperience(id)
    local status = xp and format("XP  %.2f", xp) or ""
    local armored, factor = Spring.GetUnitArmored(id)
    if built and built < 1 then
        status = format("Built  %d%%", built * 100)
    elseif armored and factor and factor > 0 and factor < 1 then
        status = format("Armor  +%d%%", (1 / factor - 1) * 100)
    end
    d.detail = status .. "      Cost  " .. number(def.metalCost + def.energyCost / 60)
        .. "      Range  " .. number(Spring.GetUnitMaxRange(id) or def.maxWeaponRange)
    local makeM, useM, makeE, useE = Spring.GetUnitResources(id)
    if makeM then
        d.m = output(makeM, useM)
        d.e = output(makeE, useE)
    end
    return d
end

local function showText(value, id)
    local lines = {}
    for line in value:gmatch("[^\r\n]+") do
        if not line:find("^UnitDefID %d+") then lines[#lines + 1] = line end
    end
    if #lines > 0 then
        setPanel({lines = lines, raw = value, icon = id and ui.Icon(id)})
    else
        cachedKey = nil
    end
end

local function refresh(hover)
    if hover and hover < 0 and UnitDefs[-hover] then
        local def = UnitDefs[-hover]
        return setPanel({
            name = def.humanName, description = def.tooltip, icon = ui.Icon(-hover),
            detail = "Health  " .. number(def.health) .. "      Build time  " .. number(def.buildTime),
            m = number(def.metalCost), e = number(def.energyCost),
        })
    end
    if hover then
        local tip = (WG.Red and WG.Red.GetSetTooltip()) or Spring.GetCurrentTooltip() or ""
        local morph = tonumber(tip:match("UnitDefID (%d+)"))
        return showText(tip, morph and UnitDefs[morph] and morph)
    end
    local mx, my = Spring.GetMouseState()
    local kind, id = Spring.TraceScreenRay(mx, my, false, true)
    if kind == "feature" then return showText(Spring.GetCurrentTooltip() or "") end
    if kind ~= "unit" then id = #selected == 1 and selected[1] or nil end
    if id then
        local data = unitPanel(id, Spring.GetUnitDefID(id))
        if data then return setPanel(data) end
    elseif #selected > 1 then
        summary = summary or selectionSummary()
        if summary then
            if #selected <= 64 then
                local hp, maximum = 0, 0
                for i = 1, #selected do
                    local h, m = Spring.GetUnitHealth(selected[i])
                    hp, maximum = hp + (h or 0), maximum + (m or 0)
                end
                setHealth(summary, hp, maximum)
            end
            return setPanel(summary)
        end
    end
    showText(Spring.GetCurrentTooltip() or "")
end

function widget:SelectionChanged(units)
    selected, summary, elapsed = units, nil, 1
end

function widget:ViewResize(vsx, vsy)
    scale = ui.Scale(vsx, vsy) * 0.75
    cachedKey, elapsed = nil, 1
end

function widget:Initialize()
    self:ViewResize(Spring.GetViewGeometry())
    self:SelectionChanged(Spring.GetSelectedUnits())
    gl.TextureInfo(metal)
    gl.TextureInfo(energy)
    Spring.SetDrawSelectionInfo(false)
    Spring.SendCommands("tooltip 0")
end

function widget:Update(dt)
    elapsed = elapsed + dt
end

function widget:DrawScreen()
    if Spring.IsGUIHidden() then return end
    if oldIcons ~= WG.OtaIcons then
        oldIcons, summary, elapsed = WG.OtaIcons, nil, 1
    end
    local hover = WG.hoverID
    if hover ~= lastHover or elapsed >= 0.09 then
        lastHover, elapsed = hover, 0
        refresh(hover)
    end
    if cachedKey then ui.DrawCached(cache) end
end

function widget:Shutdown()
    ui.Release(cache)
    Spring.SetDrawSelectionInfo(true)
    Spring.SendCommands("tooltip 1")
end
