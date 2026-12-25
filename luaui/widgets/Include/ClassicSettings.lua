-- Build a snapshot when Options opens. Quick and detail pages share fields.
-- Each edit writes its changed values immediately. Keep native units in
-- each field (e.g. actual shadow resolution, not the drop-down row number).
local get, set = Spring.GetConfigInt, Spring.SetConfigInt
local getFloat, setFloat = Spring.GetConfigFloat, Spring.SetConfigFloat
local send = Spring.SendCommands
local floor, max, abs = math.floor, math.max, math.abs

-- Each Recoil camera has its own pan speed. Overview is fixed.
local cameras = {
    [0] = {command="viewfps", speed="FPSScrollSpeed"},
    [1] = {command="viewta", speed="OverheadScrollSpeed"},
    [2] = {command="viewspring", speed="CamSpringScrollSpeed"},
    [3] = {command="viewrot", speed="RotOverheadScrollSpeed"},
    [4] = {command="viewfree", speed="CamFreeScrollSpeed"},
    [5] = {command="viewov"},
}

-- Snow is gated by the widget. Leave its per-map weather overrides intact.
-- High uses the original light multipliers. Balanced covers fewer pixels.
-- Only Lowest disables shadows. Higher presets leave the player's choice intact.
local profiles = {
    {"Lowest", {shadows=0, lighteffects=false, grounddetail=90, grassdetail=0,
        decals=false, featuredrawdist=8000, water=0, darkenmap=0,
        darkenmap_darkenfeatures=false, snow=false, snowamount=1, snowauto=true,
        particles=0, lupseffectlevel=1, lupsdynamic=false, lups=false,
        lupsnanoeffect=1, nanobeamamount=1, construction=false}},
    {"Fast", {lighteffects=false, grounddetail=90, grassdetail=0,
        decals=false, featuredrawdist=8000, water=1, darkenmap=0,
        darkenmap_darkenfeatures=false, snow=false,
        particles=5000, lupseffectlevel=2, lupsdynamic=true, lups=false,
        lupsnanoeffect=1, nanobeamamount=2, construction=false}},
    {"Balanced", {lighteffects=true, light=1.2, radius=1, laser=1.3, laserradius=0.8,
        grounddetail=140, grassdetail=0, decals=true, featuredrawdist=12000,
        water=3, darkenmap=0, darkenmap_darkenfeatures=false,
        snow=true, snowamount=0.6, snowauto=true,
        particles=15000, lupseffectlevel=3, lupsdynamic=true, lups=true,
        lupsnanoeffect=1, nanobeamamount=3, construction=true, highlight=0.4, shader=true, teamcolor=false}},
    {"High", {lighteffects=true, light=1.3, radius=1.3, laser=1.4, laserradius=0.9,
        grounddetail=180, grassdetail=5, decals=true, featuredrawdist=16000,
        water=4, darkenmap=0, darkenmap_darkenfeatures=false,
        snow=true, snowamount=1, snowauto=true,
        particles=20000, lupseffectlevel=4, lupsdynamic=false, lups=true,
        lupsnanoeffect=1, nanobeamamount=6, construction=true, highlight=0.4, shader=true, teamcolor=false}},
}

-- Older profiles saved the one-based Water index and decal lifetime.
local function migrate(profile)
    if profile.version == 2 then return profile end
    local out = {}
    for key, value in pairs(profile) do out[key] = value end
    if type(out.water) == "number" then out.water = out.water - 1 end
    if type(out.decals) == "number" then out.decals = out.decals > 0 end
    if type(out.shadows) == "boolean" then out.shadows = out.shadows and 2048 or 0 end
    return out
end

local function indexOf(choices, value)
    for i, choice in ipairs(choices) do
        if choice[1] == value then return i end
    end
end

local function flag(value)
    return value and 1 or 0
end

local function particleQuality(value)
    return max(1, math.min(4, value))
end

local function configure(key, command)
    return function(value)
        if type(value) == "boolean" then value = flag(value) end
        set(key, value)
        if command then send(command .. " " .. value) end
    end
end

local function edgeScrolling(fullscreen)
    return get(fullscreen and "FullscreenEdgeMove" or "WindowedEdgeMove", 1) == 1
end

local function setEdgeScrolling(value)
    local enabled = flag(value)
    if get("WindowedEdgeMove", 1) ~= enabled then set("WindowedEdgeMove", enabled) end
    if get("FullscreenEdgeMove", 1) ~= enabled then set("FullscreenEdgeMove", enabled) end
end

-- Recoil stores slider values as floats, including values such as 0.89999998.
local function matches(field, value)
    return field.value == value or (field.step and abs(field.value - value) < 0.00001)
end

local function write(field, value)
    if matches(field, value) then return end
    field.value = value
    field.apply(value)
end

local function collect(handler, wg, custom, pending)
    local fields, ordered, tabs = {}, {}, {}
    local rebuild = false
    local function refreshHUD()
        local w, h = Spring.GetViewGeometry()
        for _, panel in ipairs(handler.ViewResizeList) do
            if panel.classicHUD and panel ~= widget then panel:ViewResize(w, h) end
        end
    end

    local function add(id, name, value, apply)
        local field = {id=id, name=name, value=value, apply=apply}
        fields[id] = field
        ordered[#ordered + 1] = field
        return field
    end

    local function slider(id, name, value, low, high, step, apply, suffix)
        local field = add(id, name, value, apply)
        field.min, field.max, field.step, field.suffix = low, high, step, suffix or ""
        return field
    end

    local function selectOne(id, name, value, choices, apply)
        local field = add(id, name, value, apply)
        if not indexOf(choices, value) then
            choices[#choices + 1] = {value, "Custom (" .. tostring(value) .. ")"}
        end
        field.choices = choices
        return field
    end

    local function active(name)
        return handler.knownWidgets[name] and handler.knownWidgets[name].active or false
    end
    local function enable(name, on)
        if on and not active(name) then
            handler:EnableWidget(name)
            rebuild = true
        elseif not on and active(name) then
            handler:DisableWidget(name)
            rebuild = true
        end
    end
    local function toggle(id, name, widgetName)
        if not handler.knownWidgets[widgetName] then return end
        local field = add(id, name, active(widgetName), function(on) enable(widgetName, on) end)
        field.provider = widgetName
    end
    local function settings(name)
        local widget = handler:FindWidget(name)
        if widget and widget.GetConfigData then return widget:GetConfigData() or {} end
        return handler.configData[name] or {}
    end

    -- Display and graphics. Avoid changing monitor position or window size
    -- when switching modes. Keep custom V-sync intervals until edited.
    local fullscreen = get("Fullscreen", 1) == 1
    local borderless = get("WindowBorderless", 0) == 1
    selectOne("mode", "Display mode", (fullscreen and 1 or 3) + flag(borderless),
        {{1,"Fullscreen"}, {2,"Borderless fullscreen"}, {3,"Windowed"}, {4,"Borderless window"}},
        function(mode)
            set("WindowBorderless", flag(mode % 2 == 0))
            set("Fullscreen", flag(mode <= 2))
            fields.edgescroll.value = edgeScrolling(mode <= 2)
        end)
    selectOne("vsync", "V-sync", get("VSync", -1),
        {{0,"Off"}, {-1,"Adaptive"}, {1,"On"}}, configure("VSync"))
    selectOne("msaa", "Anti-aliasing (restart)", get("MSAALevel", 0),
        {{0,"Off"}, {2,"2x"}, {4,"4x"}, {8,"8x"}, {16,"16x"}}, configure("MSAALevel"))

    -- Keep rendering effects in saved graphics presets regardless of their tab.
    -- Display mode, V-sync and MSAA stay independent of quality settings.
    local firstQualitySetting = #ordered + 1
    do
        local shadowMode = get("Shadows", 2)
        local size = get("ShadowMapSize", 2048)
        local current = shadowMode <= 0 and 0 or (shadowMode == 2 and -size or size)
        local choices = {{0,"Off"}, {-2048,"Fast (units only)"}, {1024,"Low"}, {2048,"Medium"}, {4096,"High"}, {6144,"Ultra"}}
        if active("Shadow Quality Manager") then
            -- The manager controls resolution, but Lowest must still be able to switch shadows off.
            choices = {{0,"Off"}, {current ~= 0 and current or size,"Automatic"}}
        elseif not indexOf(choices, current) then
            choices[#choices + 1] = {current, (current < 0 and "Units only " or "Full ") .. size}
        end
        selectOne("shadows", shadowMode < 0 and "Shadows (restart)" or "Shadows", current, choices,
            function(v)
                local mode = v == 0 and 0 or (v < 0 and 2 or 1)
                set("Shadows", mode)
                if v ~= 0 then set("ShadowMapSize", abs(v)) end
                if shadowMode >= 0 then send("shadows " .. mode .. " " .. (v == 0 and size or abs(v))) end
            end)
    end
    add("decals", "Ground decals", get("GroundDecals", 1) == 1, configure("GroundDecals", "grounddecals"))
    slider("grounddetail", "Ground detail", get("GroundDetail", 100), 60, 200, 1, configure("GroundDetail", "grounddetail"))
    slider("grassdetail", "Grass (restart)", get("GrassDetail", 7), 0, 10, 1, configure("GrassDetail"))
    slider("featuredrawdist", "Feature distance", getFloat("FeatureDrawDistance", 6000), 2500, 25000, 500,
        function(value)
            setFloat("FeatureDrawDistance", value)
            setFloat("FeatureFadeDistance", value * 0.8)
        end)
    selectOne("water", "Water", get("Water", 1), {{0,"Basic"}, {1,"Reflective"}, {2,"Dynamic"},
        {3,"Reflective and refractive"}, {4,"Bump-mapped"}}, configure("Water", "water"))
    if wg.darkenmap then
        slider("darkenmap", "Map darkness", wg.darkenmap.getMapDarkness(), 0, 0.5, 0.01, wg.darkenmap.setMapDarkness)
        add("darkenmap_darkenfeatures", "Darken features", wg.darkenmap.getDarkenFeatures(), wg.darkenmap.setDarkenFeatures)
    end

    slider("particles", "Particle limit", get("MaxParticles", 10000), 0, 25000, 500, configure("MaxParticles", "maxparticles"))
    toggle("lups", "Extra unit effects", "LupsManager")
    -- Nano spray and particle quality also run in LuaRules. Keep their
    -- settings available when the optional LuaUI effects manager is off.
    if fields.lups or wg.Lups then
        slider("nanobeamamount", "New build beams per frame", get("NanoBeamAmount", 6), 1, 10, 1, configure("NanoBeamAmount"))
        selectOne("lupseffectlevel", "Particle quality", particleQuality(get("LupsPriority", 3)),
            {{1,"Basic"}, {2,"Low"}, {3,"Standard"}, {4,"High"}}, configure("LupsPriority"))
        selectOne("lupsnanoeffect", "Build effect", get("LupsNanoEffect", 1),
            {{1,"Laser"}, {2,"Particles"}, {3,"None"}}, configure("LupsNanoEffect"))
        add("lupsdynamic", "Adaptive particles", get("DynamicLups", 0) == 1, configure("DynamicLups"))
    end

    -- Child controls are offered only for providers actually running. Read
    -- their live state each time, not the last LuaUI configuration snapshot.
    toggle("lighteffects", "Dynamic lights", "Light Effects")
    if wg.lighteffects then
        local data = settings("Light Effects")
        slider("light", "Brightness", data.globalLightMult or 2, 1, 3, 0.1, wg.lighteffects.setGlobalBrightness)
        slider("radius", "Radius", data.globalRadiusMult or 1, 0.6, 1.4, 0.1, wg.lighteffects.setGlobalRadius)
        slider("laser", "Laser brightness", data.globalLightMultLaser or 1.5, 0.5, 2, 0.1, wg.lighteffects.setLaserBrightness)
        slider("laserradius", "Laser radius", data.globalRadiusMultLaser or 1.5, 0.5, 2, 0.1, wg.lighteffects.setLaserRadius)
    end
    toggle("snow", "Snow", "Snow")
    if wg.snow then
        local data = settings("Snow")
        add("snowmap", "Snow on this map", wg.snow.getSnowMap(), wg.snow.setSnowMap)
        add("snowauto", "Reduce snow at low FPS", data.autoReduce ~= false, wg.snow.setAutoReduce)
        slider("snowamount", "Snow density", data.customParticleMultiplier or 1, 0.2, 2, 0.2, wg.snow.setMultiplier)
    end
    toggle("commandsfx", "Command lines", "Commands FX")
    if active("Commands FX") and wg.commandsfx then
        slider("commandopacity", "Command line opacity", wg.commandsfx.getOpacity(), 0.3, 1, 0.05, wg.commandsfx.setOpacity)
    end
    toggle("mousefx", "Mouse effects", "Mouse FX")
    toggle("construction", "Construction highlight", "Under construction gfx")
    if wg.underconstructiongfx then
        local c = wg.underconstructiongfx
        slider("highlight", "Highlight opacity", c.getOpacity(), 0.1, 0.5, 0.01, c.setOpacity)
        add("shader", "Highlight edges", c.getShader(), c.setShader)
        add("teamcolor", "Use team color", c.getTeamcolor(), c.setTeamcolor)
    end
    for i = firstQualitySetting, #ordered do ordered[i].graphics = true end

    -- These identifiers are shared by the basic and detail views.
    slider("scale", "HUD scale", max(50, math.min(110, floor(getFloat("TechaHUDScale", 1) * 100 + 0.5))), 50, 110, 5,
        function(v) setFloat("TechaHUDScale", v / 100) refreshHUD() end, "%")
    slider("opacity", "Panel opacity", floor(getFloat("TechaHUDOpacity", 0.82) * 100 + 0.5), 10, 100, 1,
        function(v)
            setFloat("TechaHUDOpacity", v / 100)
            if wg.background_opacity_custom then
                wg.background_opacity_custom[4] = v / 100
                wg.background_opacity = v / 100
            end
            refreshHUD()
        end, "%")
    if wg.healthbars then
        add("bars", "Unit health bars", wg.healthbars.getVisible(), wg.healthbars.setVisible)
    elseif handler.knownWidgets["HealthBars"] then
        add("bars", "Unit health bars", false, function(on)
            if on then
                enable("HealthBars", true)
                if wg.healthbars then wg.healthbars.setVisible(true) end
            end
        end)
    end
    if wg.OtaIcons ~= nil then
        add("ota", "Old unit icons (OTA)", wg.OtaIcons, function(v) wg.OtaIcons = v end)
    end
    slider("icons", "Minimap icons", floor(getFloat("MiniMapUnitSize", 2.5) * 40 + 0.5), 70, 145, 5,
        function(v)
            setFloat("MiniMapUnitSize", v / 40)
            send("minimap unitsize " .. v / 40)
        end, "%")
    slider("disticon", "Icon distance", get("UnitIconDist", 200), 0, 700, 10, configure("UnitIconDist", "disticon"))
    add("colors", "Simple minimap colors", get("SimpleMiniMapColors", 0) == 1, configure("SimpleMiniMapColors", "minimap simplecolors"))
    toggle("commander", "Commander alerts", "Commander Warning")
    toggle("dps", "Damage numbers", "Display DPS")
    toggle("teams", "Team platters", "TeamPlatter")
    toggle("enemyspotter", "Enemy rings", "EnemySpotter")
    toggle("pause", "Pause overlay", "Pause Screen")

    -- Use the actual per-type flags. The two switches are shortcuts for all
    -- three types, including on installations with the widget disabled.
    local rangeTypes = {{"air","air"}, {"ground","ground"}, {"nuke","anti-nuke"}}
    local function addRanges(side, label)
        local buttons = active("Defense Range") and wg.defrange and wg.defrange.enabled or settings("Defense Range").buttons
        local values = buttons and buttons[side] or {}
        local any = false
        for _, pair in ipairs(rangeTypes) do
            local value = active("Defense Range") and values[pair[1]] == true
            local f = add(side .. pair[1], label .. " " .. pair[2], value)
            f.side = side
            any = any or value
        end
        add(side, label .. " ranges", any)
    end
    if handler.knownWidgets["Defense Range"] then
        addRanges("ally", "Allied")
        addRanges("enemy", "Enemy")
    end

    slider("master", "Master volume", get("snd_volmaster", 60), 0, 200, 1, configure("snd_volmaster"), "%")
    slider("battle", "Battle sounds", get("snd_volbattle", 100), 0, 200, 1, configure("snd_volbattle"), "%")
    slider("replies", "Unit replies", get("snd_volunitreply", 100), 0, 200, 1, configure("snd_volunitreply"), "%")
    slider("ui", "Interface sounds", get("snd_volui", 100), 0, 200, 1, configure("snd_volui"), "%")
    toggle("musicplayer", "Music player", "Music Player")
    if fields.musicplayer then
        local volume = wg.music_volume or settings("Music Player").music_volume or 0.4
        slider("music", "Music", floor(volume * 100 + 0.5), 0, 100, 1,
            function(v)
                wg.music_volume = v / 100
                if active("Music Player") then
                    Spring.SetSoundStreamVolume(wg.music_volume)
                else
                    local config = handler.configData
                    config["Music Player"] = config["Music Player"] or {}
                    config["Music Player"].music_volume = wg.music_volume
                end
            end, "%")
    end
    local mode = Spring.GetCameraState().mode
    selectOne("camera", "Camera mode", mode,
        {{2,"Spring"}, {1,"Overhead"}, {3,"Rotating overhead"}, {4,"Free"}, {0,"First person"}, {5,"Overview"}},
        function(value)
            set("CamMode", value)
            send(cameras[value].command)
            rebuild = true
        end)
    local key = cameras[mode] and cameras[mode].speed
    if key then
        if mode == 4 then
            local speed = getFloat(key, 500)
            slider("movespeed", "Move Speed", speed, 10, max(5000, speed), 10, function(v) setFloat(key, v) end)
        else
            local speed = get(key, 10)
            slider("movespeed", "Move Speed", speed, 1, max(100, speed), 1, configure(key))
        end
    end
    -- Recoil's default wheel direction uses a negative speed.
    local wheel = getFloat("ScrollWheelSpeed", -25)
    local function changeWheel()
        setFloat("ScrollWheelSpeed", fields.speed.value * (fields.reverse.value and 1 or -1))
    end
    slider("speed", "Zoom Scroll Speed", abs(wheel), 1, max(100, abs(wheel)), 1, changeWheel)
    add("reverse", "Invert Zoom Scroll", wheel > 0, changeWheel)
    add("edgescroll", "Edge scrolling", edgeScrolling(fullscreen), setEdgeScrolling)
    -- At 0% Recoil still scrolls on the outermost pixel.
    local edge = floor(getFloat("EdgeMoveWidth", 0.02) * 10000 + 0.5) * 0.01
    slider("edge", "Edge scroll width", edge, 0, 2, 0.01, function(percent)
        setFloat("EdgeMoveWidth", percent / 100)
    end, "%")
    add("cursor", "Hardware cursor", get("HardwareCursor", 0) == 1, configure("HardwareCursor", "hardwarecursor"))
    if active("Cursors") and wg.cursors then
        local sets = {}
        for _, name in ipairs(wg.cursors.getcursorsets()) do sets[#sets + 1] = {name, name} end
        selectOne("cursorstyle", "Cursor style", wg.cursors.getcursor(), sets, wg.cursors.setcursor)
    end
    toggle("shake", "Camera shake", "CameraShake")
    if active("Ally Selected Units") and wg.allyselectedunits then
        add("tracked", "Select tracked player's units", wg.allyselectedunits.getSelectPlayerUnits(), wg.allyselectedunits.setSelectPlayerUnits)
    end

    toggle("repeat", "Repeat production", "Factory Auto-Repeat")
    toggle("guard", "Guard factories", "FactoryGuard")
    toggle("auto", "Auto reclaim and assist", "Auto Reclaim/Heal/Assist-Comless")
    toggle("queue", "Show build queue", "Show Builder Queue")
    toggle("area", "Area metal extraction", "Area Mex")
    toggle("snap", "Snap to metal spots", "techa_mex_snap")
    toggle("fighters", "Only fighters patrol", "OnlyFightersPatrol")
    toggle("passive", "Passive factories", "Passive labs")
    toggle("reclaim", "Reclaim by unit type", "Specific Unit Reclaimer")
    toggle("cloak", "Blacklily auto cloak", "unit_blacklily_auto_cloak")
    toggle("target", "Set target by default", "Set target default")
    toggle("quit", "Quit after game ends", "Autoquit")
    if wg.autogroup then
        add("group", "Group new units immediately", wg.autogroup.getImmediate(), wg.autogroup.setImmediate)
    end

    -- Ignore unavailable, removed and invalid fields in profiles. The
    -- recorded Custom entry is the current state, not another preset.
    local choices = {}
    local function addProfile(name, profile, isCustom)
        local values = {}
        for id, value in pairs(profile) do
            local f = fields[id]
            if f and f.graphics and type(value) == type(f.value) then
                if id == "lupseffectlevel" then value = particleQuality(value) end
                if f.min then value = math.max(f.min, math.min(f.max, value)) end
                if not f.choices or indexOf(f.choices, value) then values[id] = value end
            end
        end
        if next(values) then choices[#choices + 1] = {#choices + 1, name, values, isCustom} end
    end
    local function tab(name, groups)
        local pages = {}
        if type(groups) == "string" then groups = {{name, groups}} end
        for _, group in ipairs(groups) do
            local rows = {name=group[1]}
            for id in group[2]:gmatch("%S+") do
                local field = fields[id]
                if field then rows[#rows + 1] = field end
            end
            if #rows > 0 then pages[#pages + 1] = rows end
        end
        if #pages > 0 then tabs[#tabs + 1] = {name=name, pages=pages} end
    end
    local preset = add("preset", "Graphics quality", 0)
    preset.choices = choices
    tab("Quick", "preset msaa scale movespeed speed reverse edgescroll edge master")
    tab("Interface", {
        {"HUD & icons", "scale opacity bars dps ota disticon featuredrawdist icons colors"},
        {"Overlays", "teams enemyspotter queue commandsfx commandopacity commander pause"},
        {"Defense ranges", "ally allyground allyair allynuke enemy enemyground enemyair enemynuke"},
    })
    tab("Controls", "camera movespeed speed reverse edgescroll edge shake cursor cursorstyle mousefx tracked")
    tab("Game", "repeat passive guard fighters snap area auto reclaim group target cloak quit")
    tab("Graphics", {
        {"Display", "preset mode vsync msaa shadows"},
        {"Map", "grounddetail grassdetail decals featuredrawdist water darkenmap darkenmap_darkenfeatures " ..
            "snow snowmap snowamount snowauto"},
        {"Effects", "particles lupseffectlevel lupsdynamic lups " ..
            "lighteffects light radius laser laserradius lupsnanoeffect nanobeamamount " ..
            "construction highlight shader teamcolor"},
    })
    tab("Sound", "master battle replies ui musicplayer music")
    for _, pair in ipairs(profiles) do addProfile(pair[1], pair[2]) end
    local names = {}
    for name in pairs(custom) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do addProfile(name, migrate(custom[name]), true) end

    local function detectProfile()
        for i, choice in ipairs(choices) do
            local match = true
            for key, value in pairs(choice[3]) do
                if not matches(fields[key], value) then match = false break end
            end
            if match then return i end
        end
        return 0
    end
    -- Enabling a widget exposes new controls. Apply just those settings
    -- from the freshly validated profile, using the new widget's callbacks.
    if pending then
        for _, choice in ipairs(choices) do
            if choice[2] == pending[2] and choice[4] == pending[4] then
                for _, field in ipairs(ordered) do
                    local v = choice[3][field.id]
                    if v ~= nil and pending[3][field.id] == nil then write(field, v) end
                end
                break
            end
        end
    end
    preset.value = detectProfile()
    local function applyRanges()
        local on = fields.ally.value or fields.enemy.value
        if on then enable("Defense Range", true) end
        if wg.defrange then
            for _, side in ipairs({"ally", "enemy"}) do
                for _, pair in ipairs(rangeTypes) do
                    wg.defrange.enabled[side][pair[1]] = fields[side .. pair[1]].value
                end
            end
        end
        if not on then enable("Defense Range", false) end
    end

    local function edit(f, value)
        local oldPreset = preset.value
        rebuild = false
        if f == preset then
            local values = choices[value][3]
            -- Apply child controls before shutting down their providers.
            for _, field in ipairs(ordered) do
                local v = values[field.id]
                if v ~= nil and not (field.provider and not v) then write(field, v) end
            end
            for _, field in ipairs(ordered) do
                if field.provider and values[field.id] == false then write(field, false) end
            end
            if values.lighteffects and wg.lighteffects and not wg.lighteffects.getDeferred() then
                wg.lighteffects.setDeferred(true)
            end
            preset.value = value
        elseif f.id == "ally" or f.id == "enemy" then
            f.value = value
            for _, pair in ipairs(rangeTypes) do fields[f.id .. pair[1]].value = value end
            applyRanges()
        elseif f.side then
            f.value = value
            local side = f.side
            fields[side].value = fields[side.."air"].value or fields[side.."ground"].value or fields[side.."nuke"].value
            applyRanges()
        else
            write(f, value)
            if f.graphics then preset.value = detectProfile() end
        end
        -- Widget toggles and camera changes can replace controls and callbacks.
        local updated = rebuild and collect(handler, wg, custom, f == preset and choices[value])
        return updated, oldPreset ~= preset.value
    end
    local function deletePreset(index)
        local choice = choices[index]
        if not choice[4] then return end
        custom[choice[2]] = nil
        table.remove(choices, index)
        for i = index, #choices do choices[i][1] = i end
        preset.value = detectProfile()
    end
    local function save(name)
        for _, choice in ipairs(choices) do
            if choice[2] == name then return false end
        end
        local data = {version=2}
        for _, f in ipairs(ordered) do
            if f.graphics then data[f.id] = f.value end
        end
        custom[name] = data
        addProfile(name, data, true)
        return true
    end
    return {tabs=tabs, edit=edit, save=save, deletePreset=deletePreset}
end

return collect
