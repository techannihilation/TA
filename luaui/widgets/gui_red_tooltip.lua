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
local getUnitResources = Spring.GetUnitResources
local getHealth, getCosts = Spring.GetUnitHealth, Spring.GetUnitCosts
local getXP, getRange, getTeam = Spring.GetUnitExperience, Spring.GetUnitMaxRange, Spring.GetUnitTeam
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
    if n > 0 and n < 10000 and n % 1 ~= 0 then return format("%.1f", n) end
    return number(n)
end

local function fit(label, x, y, size, room, opts, ...)
    local w = ui.Width(label, size)
    if w > room then size = size * room / w end
    text(label, x, y, size, opts or "v", ...)
end

local function image(texture, x, y, size)
    color(1, 1, 1, 1)
    gl.Texture(texture)
    gl.TexRect(x, y, x + size, y + size)
    gl.Texture(false)
end

local function resource(texture, x, y, value, room)
    image(texture, x - 3.5, y - 8.5, 17)
    fit(value, x + 13, y, 12.6, room)
end

-- Wrap at the normal HUD font size only when rebuilding the cached panel.
local function drawLines(lines, x)
    local room, size = 247 - x, 12.5
    local rows, titleEnd = {}, 0
    for i, line in ipairs(lines) do
        -- Inline RGB codes can contain whitespace bytes.
        if line:find("\255", 1, true) or ui.Width(line, size) <= room then
            rows[#rows + 1] = line
        else
            local row
            for word in line:gmatch("%S+") do
                local nextRow = row and (row .. " " .. word) or word
                if row and ui.Width(nextRow, size) > room then
                    rows[#rows + 1] = row
                    row = word
                else
                    row = nextRow
                end
            end
            rows[#rows + 1] = row or line
        end
        if i == 1 then titleEnd = #rows end
    end
    local step = min(14, 63 / #rows)
    local y = 37 + (#rows - 1) * step * 0.5
    for i, row in ipairs(rows) do
        fit(row, x, y, min(step, size), room, nil, i <= titleEnd and ui.text or ui.muted)
        y = y - step
    end
end

local function panel()
    local d = panelData
    gl.PushMatrix()
    gl.Scale(scale, scale, 1)
    ui.Panel(0, 0, 255, 74)
    -- Give group costs and both resource rates the full bottom row.
    local right, bottom = d.group and 52 or 65, d.group and 20 or 7
    local x = d.icon and right + 8 or 8
    if d.icon then
        ui.Button(6, bottom, right, 66)
        local pad = 2 * ui.iconFrame
        ui.IconRect(d.icon, 6 + pad, bottom + pad, right - pad, 66 - pad)
    end
    ui.BeginText()
    if d.lines then
        drawLines(d.lines, x)
    else
        -- With health on the second row, keep the role in the heading.
        -- Give long roles their own line instead of shrinking the unit name.
        local titleEnd = d.owner and 241 - min(51, ui.Width(d.owner, 12.5)) or 247
        local role = d.hp and d.description
        local roleX = role and x + ui.Width(d.name, 14) + 6
        local stacked = role and (d.group or d.status or roleX + ui.Width(role, 11.5) > titleEnd)
        local titleY = stacked and 63 or 59
        fit(d.name, x, titleY, 14, titleEnd - x, nil, ui.text)
        if d.owner then
            fit(d.owner, 247, titleY, 12.5, 51, "rv", d.r, d.g, d.b, 1)
        end
        if stacked then
            local room = 247 - x
            if d.status then
                local width = min(100, ui.Width(d.status, 12))
                fit(d.status, 247, 50, 12, width, "rv", ui.muted)
                room = room - width - 5
            end
            fit(role, x, 50, 12.5, room, nil, ui.muted)
        elseif role then
            fit(role, roleX, titleY, 12.5, titleEnd - roleX, nil, ui.muted)
        end
        if d.hp then
            local y = stacked and 37 or 42
            local barEnd = min(178, 240 - ui.Width(d.hp, 12))
            color(0.026, 0.044, 0.048, 1)
            rect(x, y - 2, barEnd, y + 3)
            color(d.fraction > 0.55 and ui.green or d.fraction > 0.25 and ui.accent or ui.red)
            rect(x, y - 2, x + (barEnd - x) * d.fraction, y + 3)
            text(d.hp, 247, y, 12, "rv", ui.text)
        else
            fit(d.description, x, 43, 12.8, 247 - x, nil, ui.muted)
        end
        fit(d.detail, x, stacked and 24 or 27, 12.2, 247 - x, nil, ui.muted)
        if d.group then
            resource(metal, 8, 10, d.m, 102)
            resource(energy, 129, 10, d.e, 102)
        elseif d.m then
            local y = stacked and 10 or 12
            resource(metal, x, y, d.m, 70)
            resource(energy, x + 88, y, d.e, 70)
        end
    end
    ui.EndText()
    color(1, 1, 1, 1)
    gl.PopMatrix()
end

local function setPanel(d)
    local key = table.concat({d.name or "", d.owner or "", d.hp or "", d.detail or "",
        d.description or "", d.m or "", d.e or "", d.raw or "", d.team or "", d.status or ""}, "\n")
    if cachedKey == key and cachedIcon == d.icon then return end
    cachedKey, cachedIcon = key, d.icon
    if d.icon then gl.Texture(d.icon) gl.Texture(false) end
    panelData = d
    ui.Cache(cache, panel, 0, 0, math.ceil(255 * scale), math.ceil(74 * scale))
    panelData = nil
end

local function setHealth(d, hp, maximum)
    if hp and maximum and maximum > 0 then
        d.hp = d.group and format("%.0f / %.0f", hp, maximum) or number(hp) .. " / " .. number(maximum)
        d.fraction = max(0, min(hp / maximum, 1))
    else
        d.hp, d.fraction = nil, nil
    end
end

local function output(make, use)
    return "\255\151\243\132+" .. rate(make) .. "  \255\255\132\116" .. (use > 0 and "-" .. rate(use) or "0")
end

local function setOwner(d, team)
    d.team = team
    if not team then
        d.owner = nil
    elseif team == -1 then
        d.owner = "Multiple teams"
        d.r, d.g, d.b = 1, 1, 1
    else
        local _, leader, _, ai = Spring.GetTeamInfo(team, false)
        local r, g, b = Spring.GetTeamColor(team)
        d.r, d.g, d.b = 0.2 + 0.8 * r, 0.2 + 0.8 * g, 0.2 + 0.8 * b
        local name
        if ai then
            name = select(2, Spring.GetAIInfo(team))
        elseif leader and leader >= 0 then
            name = Spring.GetPlayerInfo(leader, false)
        end
        d.owner = name or ("Team " .. team)
    end
end

local function stats(xp, cost, range)
    local experience = xp and format("XP  %.2f      ", xp) or ""
    return experience .. "Cost  " .. number(cost) .. "      Range  " .. number(range)
end

local function selectionSummary()
    local counts, types = Spring.GetSelectedUnitsCounts()
    local common, most = nil, 0
    for id, count in pairs(counts) do
        if UnitDefs[id] and count > most then common, most = id, count end
    end
    if not common then return end
    return {
        group = true, icon = ui.Icon(common),
        name = types == 1 and (#selected .. " x " .. UnitDefs[common].humanName) or (#selected .. " units"),
        description = types == 1 and UnitDefs[common].tooltip or (types .. " unit types"),
    }
end

local function updateSelection(d)
    -- Recoil updates resource rates every 15 simulation frames. Keep HP
    -- responsive for small groups without repeatedly scanning large armies.
    local frame = Spring.GetGameFrame()
    local sample = not d.frame or frame < d.frame or frame - d.frame >= 15
    if not sample and (#selected > 64 or frame == d.healthFrame) then return end
    -- In TechA a finished unit keeps its metal/energy costs and engagement
    -- range. Read the actual runtime values once per large selection. Keep
    -- sampling unfinished units (NoCost) and spectators with changing LOS.
    local readDetails = sample and (not d.stable or frame < d.frame)
    local stable = readDetails and #selected > 64 and not Spring.GetSpectatingState()
    local hp, maximum, xp, count = 0, 0, 0, 0
    local makeM, useM, makeE, useE = 0, 0, 0, 0
    local team, metalCost, energyCost, range = nil, 0, 0, 0
    for i = 1, #selected do
        local id = selected[i]
        local h, maxHP, _, _, built = getHealth(id)
        hp, maximum = hp + (h or 0), maximum + (maxHP or 0)
        if sample then
            if readDetails then
                if team ~= -1 then
                    local owner = getTeam(id)
                    if owner then team = (team and team ~= owner) and -1 or owner end
                end
                range = max(range, getRange(id) or 0)
                local _, m, e = getCosts(id)
                if m then metalCost, energyCost = metalCost + m, energyCost + e end
                if not built or built < 1 then stable = false end
            end
            local experience = getXP(id)
            if experience then xp, count = xp + experience, count + 1 end
            local mm, mu, em, eu = getUnitResources(id)
            if mm then
                makeM, useM = makeM + mm, useM + mu
                makeE, useE = makeE + em, useE + eu
            end
        end
    end
    d.healthFrame = frame
    setHealth(d, hp, maximum)
    if not sample then return end
    d.frame = frame
    if readDetails then
        d.stable, d.team, d.range = stable, team, range
        d.cost = metalCost + energyCost / 60
        d.metal, d.energy = number(metalCost), number(energyCost)
    end
    setOwner(d, d.team)
    d.detail = stats(count > 0 and xp / count, d.cost, d.range)
    d.m = d.metal .. "   " .. output(makeM, useM)
    d.e = d.energy .. "   " .. output(makeE, useE)
end

local function unitPanel(id, defID)
    local def, team = UnitDefs[defID], getTeam(id)
    if not def or not team then return end
    local d = {icon = ui.Icon(defID), name = def.humanName, description = def.tooltip}
    setOwner(d, team)
    local hp, maximum, _, _, built = getHealth(id)
    setHealth(d, hp, maximum)
    local armored, factor = Spring.GetUnitArmored(id)
    if built and built < 1 then
        d.status = format("Built  %d%%", built * 100)
    elseif hp and factor and factor > 0 and factor < 1 then
        d.status = format("%s +%.0f%%  %s HP", armored and "Armor" or "If armored",
            (1 / factor - 1) * 100, number(hp / factor))
    end
    local xp = getXP(id)
    local cost = def.metalCost + def.energyCost / 60
    if xp then
        local _, m, e = getCosts(id)
        if m then cost = m + e / 60 end
    end
    d.detail = stats(xp, cost, getRange(id) or def.maxWeaponRange)
    local makeM, useM, makeE, useE = getUnitResources(id)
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
            updateSelection(summary)
            return setPanel(summary)
        end
    end
    showText(Spring.GetCurrentTooltip() or "")
end

function widget:SelectionChanged(units)
    selected, summary, elapsed = units, nil, 1
end

-- A transfer or a change of viewing team can keep the same selection.
function widget:UnitGiven()
    if summary then summary.stable = false end
end
widget.UnitTaken = widget.UnitGiven
widget.PlayerChanged = widget.UnitGiven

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
