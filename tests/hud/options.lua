-- Run from the repository root with lua5.1 tests/hud/options.lua.
local function noop() end
local prefs = {VSync = -2, ScrollWheelSpeed = -40, Shadows = 0, ShadowMapSize = 4096}
local function read(k, fallback)
    return prefs[k] or fallback
end
local writes, commands = 0, {}
local function save(k, v)
    prefs[k] = v
    writes = writes+1
end
local width, height = 1024, 576
local function sizes() return width, height end
local spring = {
    GetConfigFloat = read, GetConfigInt = read, SetConfigFloat = save, SetConfigInt = save,
    Echo = noop, SendCommands = function(command) commands[command] = true end,
    IsGUIHidden = function() return false end, GetViewGeometry = sizes,
    GetMouseState = function() return 0, 0 end,
    GetCameraState = function() return {mode=prefs.CamMode or 2} end,
}
local visible, resized, lists = true, 0, 0
local callbacks = {}
local wg = {
    OtaIcons = false,
    healthbars = {
        setVisible = function(v) visible = v end,
        getVisible = function() return visible end,
    },
    defrange = {enabled = {ally = {air=true}, enemy = {ground=true}}},
}
local handler = {
    knownWidgets = {
        ["Defense Range"] = {active=true}, ["Area Mex"] = {active=true}, ["Mouse FX"] = {active=true},
        ["Show Builder Queue"] = {active=false}, ["Display DPS"] = {active=true},
    },
    configData = {}, FindWidget = noop,
    UpdateWidgetCallIn = function(_, name) callbacks[name] = true end,
    RemoveWidgetCallIn = function(_, name) callbacks[name] = nil end,
    ViewResizeList = {
        {classicHUD=true, ViewResize=function(_, w, h)
            assert(w == width and h == height)
            resized = resized+1
        end},
        {ViewResize=function() error("unrelated graphics widget was resized") end},
    },
}
-- Record each rendered label in screen pixels so clicks follow the layout.
local labels, left, bottom, scale
local gl = setmetatable({
    GetViewSizes = sizes,
    Rect = function(x1, y1, x2, y2)
        assert(not (x1 <= 0 and y1 <= 0 and x2 >= width and y2 >= height),
            "Options must not draw a fullscreen backdrop")
    end,
    GetTextWidth = function(s) return #s * 0.5 end,
    Translate = function(x, y) left, bottom = x, y end,
    Scale = function(s) scale = s end,
    Text = function(s, x, y)
        x, y = left + x*scale, bottom + y*scale
        assert(x > 0 and x < width and y > 0 and y < height, "off-screen label " .. s)
        labels[s] = {x, y}
    end,
    CreateList = function(draw)
        lists = lists+1
        labels = {}
        draw()
        return lists
    end,
}, {__index = function() return noop end})
local widget = {}
handler.ViewResizeList[3] = widget
local env = setmetatable({
    Spring = spring, widget = widget, widgetHandler = handler, WG = wg, gl = gl, GL = {},
    VFS = {},
}, {__index = _G})
local function load(path)
    return setfenv(assert(loadfile("luaui/widgets/" .. path)), env)()
end
env.VFS.Include = function(path)
    return load(assert(path:match("^LuaUI/Widgets/(.*)")))
end

-- Supported controls survive filtering. Custom profiles from the old UI use
-- a one-based water index and numeric decals. Removed keys are not applied.
local buildModel = load("Include/ClassicSettings.lua")
local profiles = {old = {water=5, edges=2, decals=2, treeradius=300, shadows=false, msaa=8}}
local minimal = buildModel({knownWidgets={}}, {}, {})
assert(#minimal.tabs == 5, "no empty Game tab without game widgets")
for _, section in ipairs(minimal.tabs) do assert(#section.pages >= 1) end
-- The light API only exists while its widget is enabled. Start from custom
-- values so turning the provider on without applying its sliders will fail.
local lups, providers = {active=false}, {}
local lights = {globalLightMult=2, globalRadiusMult=0.7, globalLightMultLaser=2, globalRadiusMultLaser=1.5}
local api = {
    getDeferred=function() return lights.enableDeferred end,
    setDeferred=function(v) lights.enableDeferred = v end,
    setGlobalBrightness=function(v) lights.globalLightMult = v end,
    setGlobalRadius=function(v) lights.globalRadiusMult = v end,
    setLaserBrightness=function(v) lights.globalLightMultLaser = v end,
    setLaserRadius=function(v) lights.globalRadiusMultLaser = v end,
}
local graphicsHandler = {
    knownWidgets={LupsManager=lups, ["Light Effects"]={active=false}, ["Under construction gfx"]={active=true}},
    FindWidget=noop, configData={["Light Effects"]=lights},
    EnableWidget=function(self, name)
        self.knownWidgets[name].active = true
        if name == "Light Effects" then providers.lighteffects = api end
    end,
    DisableWidget=function(self, name)
        self.knownWidgets[name].active = false
        if name == "Light Effects" then providers.lighteffects = nil end
    end,
}
prefs.LupsPriority = 5
local effects = buildModel(graphicsHandler, providers, {Maximum = {version=2, lupseffectlevel=5}})
local function snapshot(model)
    local result = {}
    for _, section in ipairs(model.tabs) do
        for _, page in ipairs(section.pages) do
            for _, f in ipairs(page) do result[f.id] = f end
        end
    end
    return result
end
local graphicFields = snapshot(effects)
local quality = graphicFields.lupseffectlevel
assert(quality.value == 4 and #quality.choices == 4 and quality.choices[4][2] == "High")
assert(writes == 0, "opening options must not rewrite particle quality")
effects.edit(quality, 2)
assert(prefs.LupsPriority == 2, "particle quality must work without extra unit effects")
effects.edit(graphicFields.preset, #graphicFields.preset.choices)
assert(quality.value == 4 and prefs.LupsPriority == 4, "saved particle quality must stay in range")
local presetIndex = {}
for i, choice in ipairs(graphicFields.preset.choices) do presetIndex[choice[2]] = i end
effects.edit(graphicFields.msaa, 2)
local function choose(name)
    local updated = effects.edit(graphicFields.preset, presetIndex[name])
    if updated then
        effects, graphicFields = updated, snapshot(updated)
    end
    assert(graphicFields.preset.value == presetIndex[name] and prefs.MSAALevel == 2, name)
    return updated
end
choose("Fast")
assert(prefs.LupsPriority == 2 and prefs.MaxParticles == 5000 and prefs.DynamicLups == 1)
assert(prefs.NanoBeamAmount == 2 and not commands["water 1"] and not lups.active)
assert(choose("Balanced"), "changed providers require a fresh model")
assert(prefs.LupsPriority == 3 and prefs.MaxParticles == 15000 and prefs.DynamicLups == 1)
assert(prefs.NanoBeamAmount == 3 and lups.active and commands["water 3"])
assert(graphicFields.lighteffects.value and graphicFields.construction.value and lights.enableDeferred)
assert(lights.globalLightMult == 1.2 and lights.globalRadiusMult == 1)
assert(lights.globalLightMultLaser == 1.3 and lights.globalRadiusMultLaser == 0.8)
local before = writes
assert(not choose("Balanced") and writes == before, "unchanged preset was rewritten")
effects.edit(graphicFields.lupsnanoeffect, 2)
assert(presetIndex.Lowest == 1 and choose("Lowest"))
assert(not graphicFields.lighteffects.value and not graphicFields.construction.value and not graphicFields.radius)
assert(prefs.DynamicLups == 0 and prefs.LupsNanoEffect == 1)
assert(not lups.active and prefs.LupsPriority == 1 and prefs.NanoBeamAmount == 1)
assert(prefs.MaxParticles == 0 and prefs.Water == 0 and prefs.GroundDetail == 90)
assert(prefs.FeatureDrawDistance == 8000)
choose("High")
assert(prefs.LupsPriority == 4 and prefs.MaxParticles == 20000 and prefs.DynamicLups == 0)
assert(prefs.NanoBeamAmount == 6 and prefs.GrassDetail == 5 and prefs.GroundDecals == 1)
assert(lights.globalLightMult == 1.3 and lights.globalRadiusMult == 1.3)
assert(lights.globalLightMultLaser == 1.4 and lights.globalRadiusMultLaser == 0.9)
lights.globalRadiusMultLaser = 0.89999998
assert(snapshot(buildModel(graphicsHandler, providers, {})).preset.value == presetIndex.High)
choose("Balanced")
assert(lights.globalRadiusMult == 1 and prefs.LupsPriority == 3)
choose("Fast")
writes, commands, prefs.MaxParticles = 0, {}, nil
local model = buildModel(handler, wg, profiles)
local fields, tabs = {}, {}
for _, section in ipairs(model.tabs) do
    tabs[section.name] = section.pages
    for _, page in ipairs(section.pages) do
        assert(#page <= (page.name == "Effects" and 15 or 13))
        if #section.pages > 1 then assert(page.name, "each subpage needs a name") end
        for _, field in ipairs(page) do
            assert(not fields[field.id] or fields[field.id] == field)
            fields[field.id] = field
        end
    end
end
assert(#model.tabs == 6 and #tabs.Quick[1] == 9)
assert(#tabs.Graphics == 3 and #tabs.Interface == 3, "compact detail pages")
local function shows(page, field)
    for _, row in ipairs(page) do
        if row == field then return true end
    end
    return false
end
assert(not shows(tabs.Quick[1], fields.bars))
assert(tabs.Quick[1][2] == fields.msaa and shows(tabs.Graphics[1], fields.msaa))
assert(not fields.edges, "Map extensions should not be offered in Options")
for _, choice in ipairs(fields.preset.choices) do
    assert(choice[3].edges == nil, "Presets must ignore removed map extensions")
    assert(choice[3].msaa == nil, "Presets must ignore anti-aliasing")
end
assert(tabs.Interface[1][3] == fields.bars and tabs.Interface[1][4] == fields.dps)
assert(shows(tabs.Interface[2], fields.queue) and not shows(tabs.Game[1], fields.queue))
assert(shows(tabs.Interface[3], fields.ally) and shows(tabs.Interface[3], fields.enemy))
assert(shows(tabs.Controls[1], fields.mousefx))
assert(shows(tabs.Interface[1], fields.ota), "old icons should be on the first Interface page")
assert(shows(tabs.Interface[1], fields.featuredrawdist) and shows(tabs.Graphics[2], fields.featuredrawdist))
for _, id in ipairs({"movespeed", "speed", "reverse", "edgescroll", "edge"}) do
    assert(shows(tabs.Quick[1], fields[id]) and shows(tabs.Controls[1], fields[id]))
end
model.edit(fields.ota, true)
assert(wg.OtaIcons and writes == 0, "the current artwork should change instantly")
assert(not fields.bloom and not fields.treeradius and not fields.laser)
assert(fields.shadows.value == 0 and fields.vsync.value == -2)
assert(fields.ally.value and fields.allyair.value and not fields.allyground.value)
model.edit(fields.preset, #fields.preset.choices)
assert(fields.msaa.value == 2 and prefs.MSAALevel == 2)
assert(fields.water.value == 4 and fields.decals.value == true)
model.edit(fields.speed, 28)
model.edit(fields.ally, true)
model.edit(fields.allyair, false)
model.edit(fields.icons, 120)
assert(writes == 4 and commands["water 4"], "each changed setting should be written once")
assert(prefs.ScrollWheelSpeed == -28 and prefs.VSync == -2)
assert(prefs.MiniMapUnitSize == 3 and commands["minimap unitsize 3"])
assert(wg.defrange.enabled.ally.ground and not wg.defrange.enabled.ally.air)
assert(wg.defrange.enabled.enemy.ground)
assert(not prefs.TreeRadius and not prefs.GroundScarAlphaFade)

-- Inversion only changes the sign, including after a speed edit.
assert(not fields.reverse.value and fields.movespeed.value == 10)
model.edit(fields.reverse, true)
assert(prefs.ScrollWheelSpeed == 28)
model.edit(fields.speed, 42)
assert(prefs.ScrollWheelSpeed == 42)
model.edit(fields.reverse, false)
model.edit(fields.speed, 28)
assert(prefs.ScrollWheelSpeed == -28)

-- Width and scrolling are independent in both display modes.
assert(not fields.edgedynamic and fields.edgescroll.value)
assert(fields.edge.min == 0 and fields.edge.max == 2 and fields.edge.step == 0.01)
assert(fields.edge.value == 2)
local edgeWrites = writes
model.edit(fields.edge, 0)
assert(prefs.EdgeMoveWidth == 0 and fields.edgescroll.value and writes == edgeWrites + 1)
model.edit(fields.edgescroll, false)
assert(prefs.FullscreenEdgeMove == 0 and prefs.WindowedEdgeMove == 0)
model.edit(fields.edge, 0.01)
assert(math.abs(prefs.EdgeMoveWidth - 0.0001) < 1e-8)
assert(prefs.FullscreenEdgeMove == 0 and prefs.WindowedEdgeMove == 0)
model.edit(fields.edgescroll, true)
assert(prefs.FullscreenEdgeMove == 1 and prefs.WindowedEdgeMove == 1)
prefs.WindowedEdgeMove = 0
model.edit(fields.mode, 3)
assert(not fields.edgescroll.value and fields.edge.value == 0.01)
model.edit(fields.mode, 1)
assert(fields.edgescroll.value and fields.edge.value == 0.01)

-- Exercise the widget itself with the mouse and keyboard.
load("gui_options.lua")
local presets = {}
for i=1,10 do presets["User "..i] = {version=2, particles=i*500} end
widget:SetConfigData({customPresets=presets})
prefs.EdgeMoveDynamic, prefs.EdgeMoveWidth = 0, 0.05
widget:Initialize()
assert(prefs.EdgeMoveDynamic == 1 and prefs.EdgeMoveWidth == 0.02)
assert(next(callbacks) == nil)
local function click(name, button)
    button = button or 1
    local pos = assert(labels[name], "missing control " .. name)
    local x, y = math.floor(pos[1]), math.floor(pos[2])
    assert(widget:MousePress(x, y, button))
    widget:MouseRelease(x, y, button)
    widget:DrawScreen()
end
wg.options.toggle(true)
widget:DrawScreen()
widget:DrawScreen()
assert(lists == 1, "idle settings must reuse the display list")
assert(callbacks.DrawScreen and callbacks.IsAbove and callbacks.Update)
assert(not labels.Apply and not labels.Cancel)
local previous = writes
-- Dropdown scrolling and navigation must not write settings.
click(fields.preset.name)
assert(labels.Fast and not labels["User 9"])
for i=1,10 do widget:MouseWheel(false) end
widget:DrawScreen()
assert(labels["User 9"] and not labels.Fast, "the long preset list should scroll")
click("User 9", 3)
assert(presets["User 9"] and labels["Right-click again to delete User 9"])
assert(widget:KeyPress(27, {}) and wg.options.isvisible(), "Escape closes only the open dropdown")
widget:DrawScreen()
assert(presets["User 9"] and writes == previous)
click(fields.preset.name)
click("Lowest")
assert(labels.Lowest and prefs.MaxParticles == 0 and prefs.Water == 0)
click(fields.preset.name)
click("Fast")
assert(prefs.Water == 1 and writes > previous, "preset changes must be live")
previous = writes
assert(labels.Fast and not labels.Balanced, "the preset menu should close after selection")
click(fields.msaa.name)
click("8x")
assert(prefs.MSAALevel == 8 and labels.Fast, "MSAA must not change the active preset")
click("Graphics")
assert(labels["8x"] and labels.Fast)
click(fields.preset.name)
click("High")
click("Quick")
assert(labels.High and labels["8x"] and prefs.MSAALevel == 8)
local savedHigh = widget:GetConfigData()
assert(savedHigh.preferredWater == 4)
prefs.Water, commands["water 4"] = 0, nil
widget:SetConfigData(savedHigh)
assert(commands["water 4"] and prefs.MSAALevel == 8, "restore the chosen water mode after a map override")
click(fields.preset.name)
click("Fast")
assert(labels.Fast and labels["8x"] and prefs.MSAALevel == 8)
for _, size in ipairs({{1024, 576}, {1280, 960}, {1920, 1080}}) do
    width, height = unpack(size)
    widget:ViewResize()
    widget:DrawScreen()
    local spacing = labels[fields.preset.name][2] - labels[fields.msaa.name][2]
    assert(spacing > 0 and spacing <= 30*scale, "Quick settings should use compact rows")
    assert(width - 2*left < 520*scale, "settings should fit a compact window")
    for tab=1,#model.tabs do
        assert(widget:KeyPress(9, {}))
        widget:DrawScreen()
        local pages = model.tabs[tab % #model.tabs + 1].pages
        for _, page in ipairs(pages) do
            for _, f in ipairs(page) do assert(labels[f.name], "missing row " .. f.name) end
            assert(widget:MouseWheel(false))
            widget:DrawScreen()
        end
        if #pages > 1 then
            for i=#pages,1,-1 do
                click(pages[i].name)
                assert(labels[pages[i][1].name], "subpage click missed " .. pages[i].name)
            end
        end
    end
end
click("Interface")
assert(labels[fields.ota.name])
click(fields.bars.name)
assert(not visible and wg.options.isvisible(), "checkbox should take effect while open")
click(fields.bars.name)
assert(visible, "undoing a change must also be live")
local distanceY = labels["Feature distance"][2]
local trackMid = left + 324*scale
local beforeDrag, oldWrites = lists, writes
assert(widget:MousePress(trackMid, distanceY, 2))
widget:MouseMove(trackMid+120, distanceY-50)
widget:MouseRelease(trackMid+120, distanceY-50, 2)
widget:DrawScreen()
assert(lists == beforeDrag and writes == oldWrites, "middle drag changed settings or rebuilt Options")
assert(widget:MousePress(trackMid+120, distanceY-50, 1))
widget:MouseRelease(trackMid+120, distanceY-50, 1)
assert(widget:MousePress(trackMid+120, distanceY-50, 2))
widget:MouseMove(trackMid, distanceY)
widget:MouseRelease(trackMid, distanceY, 2)
widget:DrawScreen()
assert(prefs.FeatureDrawDistance == 14000 and prefs.FeatureFadeDistance == 11200)
click("Graphics")
click("Map")
assert(labels["Feature distance"] and labels["14000"])
click("Controls")
assert(labels["Move Speed"] and labels["Zoom Scroll Speed"] and labels["Invert Zoom Scroll"])
local function setMoveSpeed()
    local y = labels["Move Speed"][2]
    local x = left + 214*scale
    assert(widget:MousePress(x, y, 1))
    widget:MouseRelease(x, y, 1)
    widget:DrawScreen()
end
prefs.OverheadScrollSpeed = 40
setMoveSpeed()
assert(prefs.CamSpringScrollSpeed == 1 and prefs.OverheadScrollSpeed == 40)
for _, camera in ipairs({
    {"Overhead", "viewta", "OverheadScrollSpeed", 40, 1},
    {"Rotating overhead", "viewrot", "RotOverheadScrollSpeed", 10, 1},
    {"Free", "viewfree", "CamFreeScrollSpeed", 500, 10},
    {"First person", "viewfps", "FPSScrollSpeed", 10, 1},
}) do
    click("Camera mode")
    click(camera[1])
    assert(commands[camera[2]] and labels[tostring(camera[4])], "stale speed for " .. camera[1])
    setMoveSpeed()
    assert(prefs[camera[3]] == camera[5] and prefs.ScrollWheelSpeed == -28)
end
click("Camera mode")
click("Overview")
assert(not labels["Move Speed"], "fixed camera cannot pan")
click("Camera mode")
widget:MouseWheel(true)
widget:DrawScreen()
click("Spring")
assert(labels["Move Speed"] and labels["1"])
click("Invert Zoom Scroll")
assert(prefs.ScrollWheelSpeed == 28)
click("Quick")
click("Invert Zoom Scroll")
assert(prefs.ScrollWheelSpeed == -28)
click("Controls")
previous = writes
local edgeY = labels[fields.edge.name][2]
local trackStart = left + 214*scale
assert(not labels["Gradual edge scrolling"] and labels["2%"])
for i=0,200 do
    local x = math.floor(trackStart + 216*scale*i/200 + 0.5)
    assert(widget:MousePress(x, edgeY, 1))
    widget:MouseRelease(x, edgeY, 1)
    assert(math.abs(prefs.EdgeMoveWidth - i/10000) < 1e-8)
end
assert(writes == previous + 201, "each width step should only write the width")
assert(prefs.WindowedEdgeMove == 0 and prefs.FullscreenEdgeMove == 1)
click("Edge scrolling")
assert(prefs.WindowedEdgeMove == 0 and prefs.FullscreenEdgeMove == 0)
click("Quick")
assert(labels["2%"])
local quickY = labels["Edge scroll width"][2]
assert(widget:MousePress(trackStart, quickY, 1))
widget:MouseRelease(trackStart, quickY, 1)
widget:DrawScreen()
assert(labels["0%"] and prefs.EdgeMoveWidth == 0)
click("Edge scrolling")
assert(prefs.WindowedEdgeMove == 1 and prefs.FullscreenEdgeMove == 1 and prefs.EdgeMoveWidth == 0)
previous = writes
-- Drag through both endpoints, with enough motion events to exercise
-- coalescing. The Options panel must stay still during live HUD changes.
local ui = load("Include/Classic.lua")
local x, y = left + 214*scale, labels[fields.scale.name][2]
local target = left + 430*scale
local originalLeft, originalBottom = left, bottom
assert(widget:MousePress(x, y, 1))
assert(prefs.TechaHUDScale == 0.50 and resized == 1)
assert(ui.Scale(1024, 576) == 0.50 and ui.Scale(1920, 1080) == 1.875 * 0.50)
widget:DrawScreen()
assert(labels["50%"] and left == originalLeft and bottom == originalBottom)
local dragLists = lists
for n=1,100 do widget:MouseMove(x + (target-x)*n/100, y) end
widget:Update()
widget:DrawScreen()
assert(labels["110%"] and prefs.TechaHUDScale == 1.10 and resized == 2)
assert(dragLists == lists, "dragging should redraw only the active slider")
widget:MouseRelease(target, y, 1)
assert(writes == previous + 2 and resized == 2)
assert(widget:MousePress(target, y, 1))
widget:MouseMove(x, y)
widget:KeyPress(27, {})
assert(not wg.options.isvisible() and prefs.TechaHUDScale == 0.50 and resized == 3)
assert(next(callbacks) == nil, "closed options should have no draw, update or hit-test work")
wg.options.toggle(true)
widget:DrawScreen()
assert(labels["50%"] and left == originalLeft and bottom == originalBottom)
assert(widget:MousePress(x, y, 1))
widget:MouseRelease(target, y, 1)
assert(prefs.TechaHUDScale == 1.10 and resized == 4, "release between updates was lost")
click("Interface")
wg.background_opacity_custom = {0,0,0,1}
local opacityY = labels[fields.opacity.name][2]
assert(widget:MousePress(x, opacityY, 1))
widget:MouseRelease(x, opacityY, 1)
assert(prefs.TechaHUDOpacity == 0.10 and wg.background_opacity_custom[4] == 0.10)
assert(resized == 5)
click(fields.ota.name)
assert(not wg.OtaIcons)
widget:KeyPress(13, {})
assert(not wg.options.isvisible() and next(callbacks) == nil)
wg.options.toggle(true)
widget:DrawScreen()
click(fields.preset.name)
for i=1,10 do widget:MouseWheel(false) end
widget:DrawScreen()
click("User 9", 3)
click("Right-click again to delete User 9", 3)
assert(not presets["User 9"] and presets["User 8"])
local closeX, closeY = left + 478*scale, labels.Options[2]
assert(widget:MousePress(closeX, closeY, 1))
widget:MouseRelease(closeX, closeY, 1)
assert(not wg.options.isvisible() and next(callbacks) == nil)
-- Toggling a provider must rebind the dependent row to its live API.
local fx, alpha = {active=false}, 0.8
handler.knownWidgets["Commands FX"] = fx
function handler:EnableWidget(name)
    assert(name == "Commands FX")
    fx.active = true
    local api = {
        getOpacity = function() return alpha end,
        setOpacity = function(v) assert(fx.active) alpha = v end,
    }
    wg.commandsfx = api
end
function handler:DisableWidget(name)
    assert(name == "Commands FX")
    fx.active, wg.commandsfx = false, nil
end
wg.options.toggle(true)
widget:DrawScreen()
click("Interface")
click("Overlays")
assert(not labels["Command line opacity"])
click("Command lines")
local row = labels["Command line opacity"]
assert(row and fx.active)
assert(widget:MousePress(x, row[2], 1))
widget:MouseRelease(x, row[2], 1)
assert(alpha == 0.30)
assert(widget:TextCommand("savepreset Effects"))
local saved = presets.Effects
assert(saved.edges == nil, "Custom presets must omit map extensions")
assert(saved.msaa == nil, "Custom presets must not save anti-aliasing")
assert(saved.commandsfx and saved.commandopacity == alpha and saved.mousefx, "moved effects must stay in presets")
assert(saved.bars == nil and saved.queue == nil and saved.mode == nil and saved.vsync == nil)
click("Command lines")
assert(not fx.active and not labels["Command line opacity"])
assert(widget:MousePress(0, 0, 1))
widget:MouseRelease(0, 0, 1)
assert(wg.options.isvisible(), "click outside closed Options")
widget:KeyPress(27)
assert(not wg.options.isvisible() and next(callbacks) == nil)
-- All 15 effect rows must fit when lights and construction are expanded.
width, height = 1024, 576
handler.knownWidgets["Light Effects"] = {active=true}
handler.knownWidgets["Under construction gfx"] = {active=true}
handler.knownWidgets.LupsManager = {active=true}
handler.configData["Light Effects"] = lights
wg.lighteffects = api
wg.underconstructiongfx = {
    getOpacity=function() return 0.4 end, getShader=function() return true end,
    getTeamcolor=function() return false end,
}
wg.options.toggle(true)
widget:DrawScreen()
click("Graphics")
assert(labels.Shadows and not labels["Dynamic lights"] and not labels.Brightness)
click("Effects")
assert(labels["Particle limit"] and labels["Use team color"])
assert(labels["Dynamic lights"] and labels.Brightness and labels.Radius)
assert(labels["Laser brightness"] and labels["Laser radius"])
wg.options.toggle(false)
widget:Shutdown()
assert(not wg.options)

-- Check the actual F9 action and reload behavior, including the hidden-state
-- optimization. No polling of visible units while the bars are switched off.
env.widget, env.UnitDefs, env.FeatureDefs = {}, {}, {}
wg.healthbars = nil
spring.GetFPS, spring.GetGameRulesParam = noop, noop
spring.GetModOptions = function() return {} end
local f9, running = nil, {}
handler.RegisterGlobal, handler.DeregisterGlobal, handler.RemoveAction = noop, noop, noop
handler.AddAction = function(_, name, fn) if name == "showhealthbars" then f9 = fn end end
handler.UpdateCallIn = function(_, name) running[name] = true end
handler.RemoveCallIn = function(_, name) running[name] = false end
load("unit_healthbars.lua")
env.widget:SetConfigData({visible=false})
env.widget:Initialize()
assert(not wg.healthbars.getVisible() and running.DrawWorld == false and running.Update == false)
f9("showhealthbars", "", {})
assert(wg.healthbars.getVisible() and running.DrawWorld and running.Update)
wg.healthbars.setVisible(false)
assert(not env.widget:GetConfigData().visible)
env.widget:Shutdown()
assert(not wg.healthbars)
print("Classic settings passed")
