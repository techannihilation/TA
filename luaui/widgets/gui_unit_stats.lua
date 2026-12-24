function widget:GetInfo()
    return {
        name = "Unit Stats",
        desc = "Hold Space over a unit, build icon or morph to inspect its stats",
        author = "Niobium + Doo, TechA contributors",
        license = "GNU GPL, v2 or later",
        layer = -9999999999,
        enabled = true,
    }
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local teamInfo = VFS.Include("LuaUI/Widgets/Include/MatchTeam.lua")
local rangeConfig, rangeColors = include("Configs/defensive_range_defs.lua")
local mod = rangeConfig[string.upper(Game.modShortName or "")]
local period, areas
local min, max, floor, ceil = math.min, math.max, math.floor, math.ceil
local format = string.format
local fps = Game.gameSpeed
local getWeapon = Spring.GetUnitWeaponState
local getParam = Spring.GetUnitRulesParam
local WIDTH, HEADER, ROW, FOOTER = 432, 80, 22, 30
local metalIcon, energyIcon = "LuaUI/Images/metal.png", "LuaUI/Images/energy.png"
local definitions, weapons = {}, {}
local armorNames = {areoship = "Aeroships", crawlingbombs = "Crawling bombs", sniper_resistant = "Sniper resistant"}
local rows, count, offset, capacity = {}, 0, 0, 0
local vsx, vsy, scale, height
local cache, dirty, visible = {}, true, false
local current, unitID, useXP, explosions, morph, source
local portrait, ota, owner, health, maxHealth, lastUpdate
local rangeOpacity = 0.5
local blurX, blurY, blurW, blurH

local function number(n)
    if n == floor(n) then return tostring(n) end
    return (format("%.2f", n):gsub("%.?0+$", ""))
end

local function armorName(index)
    local name = Game.armorTypes[index] or "default"
    return armorNames[name] or name:sub(1, 1):upper() .. name:sub(2)
end

-- Engine definition fields such as weapons, damages and buildOptions return
-- fresh tables. Read them once, only for units the player actually inspects.
local function weaponStats(w)
    if weapons[w.id] then return weapons[w.id] end
    if not areas then
        period, areas = VFS.Include("LuaRules/Configs/area_damage_defs.lua", nil, VFS.RAW_FIRST)
    end
    local stats = {
        def = w, damage = {}, burst = w.salvoSize * w.projectiles,
        reload = w.stockpile and w.stockpileTime / fps or w.reload,
        area = format("%s AoE    %.0f%% edge", number(w.damageAreaOfEffect), 100 * w.edgeEffectiveness),
    }
    local dmg = w.damages
    for cat = 0, #dmg do
        if Game.armorTypes[cat] and (cat == 0 or dmg[cat] ~= dmg[0]) then
            stats.damage[#stats.damage + 1] = {armorName(cat), dmg[cat]}
        end
    end
    local effects = {}
    if dmg.paralyzeDamageTime > 0 then effects[#effects + 1] = dmg.paralyzeDamageTime .. "s paralysis" end
    if dmg.impulseBoost > 0 then effects[#effects + 1] = number(dmg.impulseBoost * 100) .. " impulse" end
    if dmg.craterBoost > 0 then effects[#effects + 1] = number(dmg.craterBoost * 100) .. " crater" end
    if #effects > 0 then stats.effects = table.concat(effects, "     ") end
    local area = areas[w.id]
    if area then
        stats.lingering = format("%s radius    %s max DPS    %ss", number(area.radius),
            number(area.damage * fps / period), number(area.duration / fps))
    end
    weapons[w.id] = stats
    return stats
end

local function rangeColor(def, slot, targets)
    local rule = mod and mod.unitList[def.name]
    local kind = rule and rule.weapons[slot]
    local ally = rangeColors.ally
    if kind == 3 then return ally.nuke end
    if kind == 2 or (not kind and not targets.surface and targets.vtol) then return ally.air.min end
    return ally.ground.min
end

local function definition(id)
    if definitions[id] then return definitions[id] end
    local def = UnitDefs[id]
    local data = {id = id, def = def, armor = armorName(def.armorType), mounts = {}}
    local seen = {}
    for slot, mount in ipairs(def.weapons) do
        local w = WeaponDefs[mount.weaponDef]
        if w and (w.range > 0 or w.isShield) and not w.name:find("teleport", 1, true) then
            local item = seen[w.id]
            if item then
                item.count = item.count + 1
            else
                item = {slot = slot, count = 1, stats = weaponStats(w),
                    color = rangeColor(def, slot, mount.onlyTargets)}
                data.mounts[#data.mounts + 1] = item
                seen[w.id] = item
            end
        end
    end
    local wind = def.windGenerator
    local output = (min(wind, Game.windMin) + min(wind, Game.windMax)) * 0.5
    if def.tidalGenerator > 0 then output = output + Game.tidal end
    data.energy = def.energyMake + output * (tonumber(def.customParams.energymultiplier) or 1)
    definitions[id] = data
    return data
end

-- Reuse row storage. A live sample only invalidates the texture when its
-- displayed values change, even if the pointer is moving over the model.
local function row(kind, a, b, c, d)
    count = count + 1
    local r = rows[count]
    if not r then
        r = {}
        rows[count] = r
    end
    if r.kind ~= kind or r.a ~= a or r.b ~= b or r.c ~= c or r.d ~= d then
        r.kind, r.a, r.b, r.c, r.d = kind, a, b, c, d
        dirty = true
    end
end

local function stat(key, value)
    row("stat", key, value)
end

local function buildOptions()
    if not current.builds then
        current.builds = {}
        for i, id in ipairs(current.def.buildOptions) do
            local b = UnitDefs[id]
            current.builds[i] = {b.humanName, number(b.metalCost), number(b.energyCost), number(b.buildTime)}
        end
    end
    if #current.builds > 0 then
        row("columns", "Build options", "Metal", "Energy", "Build time")
        for _, b in ipairs(current.builds) do row("build", b[1], b[2], b[3], b[4]) end
    end
end

local function bonus(a, b)
    return b > 0 and (a / b - 1) * 100 or 0
end

local function weaponRows(stats, title, slot, xp, damageMult, rangeMult)
    local w = stats.def
    if w.isShield then
        row("band", title, number(w.shieldRadius) .. " radius")
        stat("Shield", format("%s power     +%s/s     %s energy/s", number(w.shieldPower),
            number(w.shieldPowerRegen), number(w.shieldPowerRegenEnergy)))
        return
    end
    local reload, range, experience = stats.reload, w.range * rangeMult
    if unitID and slot and (useXP or xp > 0) then
        local liveRange = getWeapon(unitID, slot, "range") or w.range
        local liveReload = getWeapon(unitID, slot, "reloadTimeXP") or getWeapon(unitID, slot, "reloadTime") or w.reload
        if useXP then
            if not w.stockpile then reload = liveReload end
            range = liveRange * rangeMult
        end
        if xp > 0 then
            local accuracy = getWeapon(unitID, slot, "accuracy") or w.accuracy
            local aim = getWeapon(unitID, slot, "targetMoveError") or w.targetMoveError
            experience = format("%+.0f%% rate    %+.0f%% accuracy    %+.0f%% aim    %+.0f%% range",
                bonus(w.reload, liveReload), bonus(w.accuracy, accuracy), bonus(w.targetMoveError, aim), bonus(liveRange, w.range))
        end
    end
    row("band", title, slot and number(range) .. " range    " .. stats.area or stats.area)
    if experience then stat("XP bonus", experience) end
    if w.coverageRange > 0 and (w.stockpile or w.interceptor == 16 or w.interceptor == 4) then
        stat("Interception", number(w.coverageRange) .. " range")
    end
    if w.targetable == 16 then stat("Missile defense", "Targetable") end
    if stats.effects then stat("Effects", stats.effects) end
    local burst = slot and stats.burst or 1
    local shots = burst > 1 and " x" .. burst or ""
    local timing = slot and reload > 0 and number(reload) .. "s"
    for _, target in ipairs(stats.damage) do
        local damage = target[2] * damageMult
        row("damage", target[1], number(damage) .. shots, timing or nil, timing and number(damage * burst / reload) or nil)
    end
    if slot and (w.metalCost > 0 or w.energyCost > 0) then
        local cost = ""
        if w.metalCost > 0 then
            cost = number(w.metalCost) .. " metal"
            if timing then cost = cost .. "  (" .. number(w.metalCost / reload) .. "/s)" end
        end
        if w.energyCost > 0 then
            if cost ~= "" then cost = cost .. "     " end
            cost = cost .. number(w.energyCost) .. " energy"
            if timing then cost = cost .. "  (" .. number(w.energyCost / reload) .. "/s)" end
        end
        stat(w.stockpile and "Stockpile" or "Salvo cost", cost)
    end
    if stats.lingering then stat("Area damage", stats.lingering) end
end

local function armament(def, xp)
    local mult = unitID and getParam(unitID, "weaponMulti") or 1
    if explosions then
        local death, selfD = WeaponDefNames[def.deathExplosion], WeaponDefNames[def.selfDExplosion]
        row("columns", "Explosions", "Damage")
        if death then weaponRows(weaponStats(death), "Death explosion", nil, 0, mult, 1) end
        if selfD then weaponRows(weaponStats(selfD), "Self-destruct  " .. def.selfDCountdown .. "s", nil, 0, mult, 1) end
    elseif #current.mounts > 0 then
        local range = unitID and getParam(unitID, "rangeMulti") or 1
        row("columns", unitID and useXP and "Weapons  (live)" or "Weapons", "Damage", "Reload", "DPS")
        for _, item in ipairs(current.mounts) do
            local title = item.stats.def.description
            if item.count > 1 then title = format("%dx %s  (each)", item.count, title) end
            weaponRows(item.stats, title, item.slot, xp, mult, range)
        end
    end
end

local function resourceCost(team, resource, cost, progress)
    local stock, _, _, income, _, _, _, received = Spring.GetTeamResources(team, resource)
    local remaining = (1 - progress) * cost
    local text = format("%.0f spent    %.0f left", cost * progress, remaining)
    if stock and remaining > stock then
        local rate = income + received
        text = text .. (rate > 0 and format("    %ds to fund", ceil((remaining - stock) / rate)) or "    No income")
    end
    return text
end

local function payback(label, ratio, metalCost, energyCost, metal, energy)
    local cost, gain = metalCost + energyCost * ratio, metal + energy * ratio
    local text = gain > 0 and format("%.0fs payback", cost / gain) or "No net output"
    if energy > 0 and cost > 0 then text = format("%.2f%% efficiency     ", energy * 100 / cost) .. text end
    stat(label, text)
end

local function economy(def, progress)
    local time, m, e
    if unitID then
        time, m, e = Spring.GetUnitCosts(unitID)
        time = getParam(unitID, "buildTime") or time
        m = getParam(unitID, "metalCost") or m
        e = getParam(unitID, "energyCost") or e
    end
    time, m, e = time or def.buildTime, m or def.metalCost, e or def.energyCost
    row("cost", number(m), number(e), number(time))
    if progress and progress < 1 then
        local team = Spring.GetMyTeamID()
        row("band", "Construction", format("%.1f%% complete", progress * 100))
        stat("Metal", resourceCost(team, "metal", m, progress))
        stat("Energy", resourceCost(team, "energy", e, progress))
    end
    local conversion = WG.energyConversion and WG.energyConversion.convertCapacities
    local maker = conversion and conversion[current.id]
    if maker then
        stat("Conversion", format("%s E/s     %.2f metal per 1000 energy", number(maker.c), maker.e * 1000))
    end
    local metal, energy = def.metalMake, current.energy
    if def.extractsMetal > 0 and unitID then
        local makeM, useM, makeE, useE = Spring.GetUnitResources(unitID)
        if makeM then metal, energy = makeM - useM, makeE - useE end
    end
    if metal > 0 or energy > 0 then
        local output = metal ~= 0 and number(metal) .. " metal/s" or ""
        if energy ~= 0 then output = output .. (metal ~= 0 and "     " or "") .. number(energy) .. " energy/s" end
        stat(def.windGenerator > 0 and "Avg. output" or "Output", output)
        if unitID and (def.isBuilding or #current.mounts == 0) then
            local rate = Spring.GetTeamRulesParam(Spring.GetMyTeamID(), "mmAvgEffi")
            payback("Average rate", 0.015, m, e, metal, energy)
            if rate and rate > 0 then payback("Current rate", rate, m, e, metal, energy) end
        end
    end
end

local function sensor(name, base)
    return unitID and Spring.GetUnitSensorRadius(unitID, name) or base
end

local function capabilities(def, xp)
    row("band", "Unit details", "Armor class    " .. current.armor)
    local closed, factor
    if unitID then closed, factor = Spring.GetUnitArmored(unitID) end
    factor = factor or def.armoredMultiple
    if factor > 0 and factor ~= 1 then
        stat(closed and "Closed (active)" or "Closed armor", format("%.0f effective HP    %+.0f%%", maxHealth / factor, bonus(1, factor)))
    end
    if xp > 0 then stat("Experience", format("%.2f XP    %+.0f%% health", xp, bonus(maxHealth, def.health))) end
    if not (def.isBuilding or def.isFactory) then
        local move = unitID and Spring.GetUnitMoveTypeData(unitID)
        local speed = move and move.maxSpeed or def.speed
        local accel = move and (move.accRate or move.maxAcc) or def.maxAcc
        local turn = move and move.turnRate or def.turnRate
        stat("Movement", format("%.1f speed    %.1f accel    %.0f turn", speed, accel * fps * fps, turn * fps * 180 / 32767))
    end
    if def.buildSpeed > 0 then stat("Build power", number(def.buildSpeed)) end
    local los, air = sensor("los", def.losRadius), sensor("airLos", def.airLosRadius)
    local radar, sonar = sensor("radar", def.radarRadius), sensor("sonar", def.sonarRadius)
    local groundJam, seaJam = sensor("radarJammer", def.jammerRadius), sensor("sonarJammer", def.sonarJamRadius)
    local seismic = sensor("seismic", def.seismicRadius)
    stat("Sight", (air > los and "Ground  " .. number(los) .. "     Air  " .. number(air) or number(los))
        .. (def.stealth and "     Stealth" or ""))
    if radar > 0 or sonar > 0 or seismic > 0 then
        stat("Sensors", (radar > 0 and "Radar  " .. number(radar) or "")
            .. (sonar > 0 and "     Sonar  " .. number(sonar) or "") .. (seismic > 0 and "     Seismic  " .. number(seismic) or ""))
    end
    if groundJam > 0 or seaJam > 0 then
        stat("Jamming", (groundJam > 0 and "Radar  " .. number(groundJam) or "")
            .. (seaJam > 0 and "     Sonar  " .. number(seaJam) or ""))
    end
end

local function refresh()
    local def, oldCount = current.def, count
    count = 0
    local hp, maxHP, progress
    if unitID then
        local team = Spring.GetUnitTeam(unitID)
        if team ~= (owner and owner.id) then
            owner = team and teamInfo(team)
            dirty = true
        end
        local _
        hp, maxHP, _, _, progress = Spring.GetUnitHealth(unitID)
        if hp then hp = ceil(hp) end
    end
    maxHP = ceil(maxHP or def.health)
    if health ~= hp or maxHealth ~= maxHP then
        health, maxHealth, dirty = hp, maxHP, true
    end
    local xp = unitID and Spring.GetUnitExperience(unitID) or 0
    economy(def, progress)
    capabilities(def, xp)
    armament(def, xp)
    if not unitID then buildOptions() end
    if count ~= oldCount then dirty = true end
end

local function text(label, x, y, width, tint, right, size)
    size = size or 16
    local actual = ui.Width(label, size)
    if actual > width then size = size * width / actual end
    ui.Text(label, x, ui.TextBaseline(y, size), size, right and "rxn" or "xn", tint or ui.text)
end

local function header()
    local def = current.def
    ui.Button(10, height - 70, 70, height - 10)
    ui.IconRect(portrait, 11, height - 69, 69, height - 11)
    text(def.humanName, 82, height - 21, 336, ui.text, false, 21)
    text(def.name .. (unitID and "    #" .. unitID or ""), 82, height - 42, 193, ui.muted)
    if owner then
        local w = min(117, ui.Width(owner.name, 16))
        gl.Color(owner.color)
        gl.Rect(406 - w, height - 47, 415 - w, height - 38)
        text(owner.name, 420, height - 42, 117, ui.text, true)
    elseif not unitID then
        text(morph and "Morph preview" or "Build preview", 420, height - 42, 133, ui.accent, true)
    end
    local hp = (health and health .. " / " or "") .. maxHealth .. " HP"
    local fraction = health and max(0, min(1, health / max(1, maxHealth))) or 1
    local color = fraction > 0.6 and ui.green or fraction > 0.3 and ui.accent or ui.red
    local w = 326 - min(173, ui.Width(hp, 16))
    gl.Color(0, 0, 0, 0.55)
    gl.Rect(82, height - 67, 82 + w, height - 60)
    gl.Color(color)
    gl.Rect(82, height - 67, 82 + w * fraction, height - 60)
    text(hp, 420, height - 63, 173, ui.text, true)
end

local function drawRow(r, y)
    local kind = r.kind
    if kind == "stat" then
        text(r.a, 13, y, 108, ui.muted)
        text(r.b, 419, y, 290, ui.text, true)
    elseif kind == "cost" then
        gl.Color(1, 1, 1, 1)
        ui.IconRect(metalIcon, 13, y - 9, 31, y + 9)
        ui.IconRect(energyIcon, 131, y - 9, 149, y + 9)
        text(r.a, 37, y, 83)
        text(r.b, 155, y, 97, ui.accent)
        text("Build time", 261, y, 75, ui.muted)
        text(r.c, 419, y, 78, ui.text, true)
    elseif kind == "band" then
        gl.Color(0.65, 0.72, 0.79, 0.11)
        gl.Rect(1, y - ROW / 2, WIDTH - 1, y + ROW / 2)
        text(r.a, 13, y, 396 - min(225, ui.Width(r.b, 15)), ui.accent)
        text(r.b, 419, y, 225, ui.muted, true, 15)
    else
        local heading, damage = kind == "columns", kind == "damage"
        if heading then
            gl.Color(0.08, 0.10, 0.11, 0.8)
            gl.Rect(1, y - ROW / 2, WIDTH - 1, y + ROW / 2)
        end
        local tint = heading and ui.accent or ui.text
        text(r.a, 13, y, damage and 136 or 168, damage and ui.muted or tint)
        text(r.b, explosions and not r.c and 419 or 255, y, damage and 99 or 68, tint, true)
        if r.c then text(r.c, 332, y, 69, tint, true) end
        if r.d then text(r.d, 419, y, 79, damage and ui.green or tint, true) end
    end
end

local function paint()
    gl.PushMatrix()
    gl.Scale(scale, scale, 1)
    -- Floating stats can overlap chat, the roster or a build menu.
    gl.Color(0.055, 0.071, 0.082, 0.82)
    gl.Rect(1, 1, WIDTH - 1, height - 1)
    ui.Panel(0, 0, WIDTH, height)
    ui.BeginText()
    header()
    -- Keep the cost columns identifiable when scrolling through a long build list.
    local pinned = rows[offset + 1].kind == "build"
    for i = 1, min(count, capacity) do
        local index = pinned and i == 1 and count - #current.builds or offset + i
        drawRow(rows[index], height - HEADER - (i - 0.5) * ROW)
    end
    gl.Color(0.65, 0.72, 0.79, 0.24)
    gl.Rect(1, FOOTER - 1, WIDTH - 1, FOOTER)
    if capacity < count then
        text("Mouse wheel to scroll", 13, 15, 235, ui.muted, false, 15)
        text(format("%d - %d of %d", offset + (pinned and 2 or 1), offset + capacity, count), 419, 15, 160, ui.accent, true, 15)
    else
        text(explosions and "Release Shift to return" or "Shift   Explosions", 13, 15, 202, ui.muted, false, 15)
        if unitID and #current.mounts > 0 and not explosions then
            text(useXP and "Ctrl   Live values" or "Ctrl   Include XP", 419, 15, 192, useXP and ui.accent or ui.muted, true, 15)
        end
    end
    ui.EndText()
    gl.Color(1, 1, 1, 1)
    gl.PopMatrix()
end

local function hide()
    if not visible then return end
    visible, source, blurX = false, nil, nil
    if WG.guishader_api then WG.guishader_api.RemoveRect("unit_stats") end
end

function widget:ViewResize(w, h)
    vsx, vsy = w, h
    scale = min((w - 16) / WIDTH, (h - 16) / (HEADER + FOOTER + 6 * ROW),
        max(0.9, ui.BaseScale(w, h) * 0.63) * ui.ScaleFactor())
    capacity = max(1, floor(((vsy - 16) / scale - HEADER - FOOTER) / ROW))
    dirty = true
end

function widget:Initialize()
    widgetHandler:RegisterGlobal("SetOpacity_Unit_Stats", function(dark) rangeOpacity = dark end)
    self:ViewResize(Spring.GetViewGeometry())
end

function widget:Shutdown()
    hide()
    widgetHandler:DeregisterGlobal("SetOpacity_Unit_Stats")
    ui.Release(cache)
end

local function target(mx, my)
    local hover = WG.hoverID
    if hover and hover < 0 then return -hover end
    if not hover then
        local kind, id = Spring.TraceScreenRay(mx, my)
        if kind == "unit" then return Spring.GetUnitDefID(id), id end
    end
    local tip = (WG.Red and WG.Red.GetSetTooltip()) or Spring.GetCurrentTooltip() or ""
    local id = tonumber(tip:match("UnitDefID (%d+)"))
    if id then return id, nil, true end
    local _, command = Spring.GetActiveCommand()
    if command and command < 0 then return -command end
end

function widget:SelectionChanged(selected)
    if visible and morph then source = selected[1] end
end

function widget:MouseWheel(up)
    if not visible or capacity >= count then return false end
    local _, _, meta = Spring.GetModKeyState()
    if not meta then return false end
    local nextOffset = max(0, min(count - capacity, offset + (up and -3 or 3)))
    if nextOffset ~= offset then offset, dirty = nextOffset, true end
    return true
end

function widget:DrawScreen()
    local _, ctrl, meta, shift = Spring.GetModKeyState()
    if not meta or Spring.IsGUIHidden() then return hide() end
    local mx, my = Spring.GetMouseState()
    local id, unit, isMorph = target(mx, my)
    if not id or not UnitDefs[id] then return hide() end
    local changed = not visible or current.id ~= id or unitID ~= unit or morph ~= isMorph
        or ctrl ~= useXP or shift ~= explosions or ota ~= WG.OtaIcons
    if changed then
        current, unitID, morph = definition(id), unit, isMorph
        useXP, explosions, ota = ctrl, shift, WG.OtaIcons
        owner, offset, visible, dirty = nil, 0, true, true
        source = morph and Spring.GetSelectedUnits()[1]
        portrait = ui.Icon(id)
        gl.Texture(portrait)
        gl.Texture(false)
    end
    if unit or changed then
        local now = Spring.GetTimer()
        if changed or Spring.DiffTimers(now, lastUpdate) >= 0.15 then
            refresh()
            lastUpdate = now
        end
    end
    if dirty then
        offset = min(offset, max(0, count - capacity))
        height = HEADER + min(count, capacity) * ROW + FOOTER
        ui.Cache(cache, paint, 0, 0, ceil(WIDTH * scale), ceil(height * scale))
        dirty = false
    end
    local gap = 32 * scale
    local x = mx + gap
    if x + cache.w > vsx - 8 then x = mx - gap - cache.w end
    x = floor(max(8, min(vsx - cache.w - 8, x)))
    local y = floor(max(8, min(vsy - cache.h - 8, my - gap - cache.h)))
    if WG.guishader_api and (x ~= blurX or y ~= blurY or cache.w ~= blurW or cache.h ~= blurH) then
        WG.guishader_api.InsertRect(x, y, x + cache.w, y + cache.h, "unit_stats")
        blurX, blurY, blurW, blurH = x, y, cache.w, cache.h
    end
    gl.PushMatrix()
    gl.Translate(x, y, 0)
    ui.DrawCached(cache)
    gl.PopMatrix()
end

function widget:DrawWorld()
    if not source or Spring.IsGUIHidden() then return end
    local x, y, z = Spring.GetUnitBasePosition(source)
    if not x then return end
    gl.LineWidth(1.2)
    for _, item in ipairs(current.mounts) do
        local c, range = item.color, item.stats.def.range
        if range > 0 then
            gl.Color(c[1], c[2], c[3], rangeOpacity)
            gl.DrawGroundCircle(x, y, z, range, 64)
        end
    end
    gl.LineWidth(1)
    gl.Color(1, 1, 1, 1)
end
