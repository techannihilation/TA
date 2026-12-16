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
    SendCommands = function(command) commands[command] = true end,
    IsGUIHidden = function() return false end, GetViewGeometry = sizes,
    GetMouseState = function() return 0, 0 end,
    GetCameraState = function() return {mode=2} end,
}
local visible, resized, lists = true, 0, 0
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
    },
    configData = {}, FindWidget = noop,
    UpdateWidgetCallIn = noop, RemoveWidgetCallIn = noop,
    ViewResize = function() resized = resized+1 end,
}
-- Record each rendered label in screen pixels so clicks follow the layout.
local labels, left, bottom, scale
local gl = setmetatable({
    GetViewSizes = sizes,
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
local profiles = {old = {water=5, decals=2, treeradius=300, shadows=false}}
local minimal = buildModel({knownWidgets={}}, {}, {})
assert(#minimal.tabs == 5, "no empty Game tab without game widgets")
for _, section in ipairs(minimal.tabs) do assert(#section.pages >= 1) end
local effects = buildModel({knownWidgets={LupsManager={active=false}}}, {}, {})
local graphicFields = {}
for _, section in ipairs(effects.tabs) do
    for _, page in ipairs(section.pages) do
        for _, f in ipairs(page) do graphicFields[f.id] = f end
    end
end
effects.edit(graphicFields.preset, 1)
assert(graphicFields.nanobeamamount.value == 4 and not graphicFields.lups.value)
effects.edit(graphicFields.preset, 2)
assert(graphicFields.nanobeamamount.value == 6 and graphicFields.lups.value)
local model = buildModel(handler, wg, profiles)
local fields = {}
for _, section in ipairs(model.tabs) do
    for _, page in ipairs(section.pages) do
        assert(#page <= 13)
        if #section.pages > 1 then assert(page.name, "each subpage needs a name") end
        for _, field in ipairs(page) do
            assert(not fields[field.id] or fields[field.id] == field)
            fields[field.id] = field
        end
    end
end
assert(#model.tabs == 6 and #model.tabs[1].pages[1] == 5)
assert(#model.tabs[2].pages == 3 and #model.tabs[3].pages == 2, "compact detail pages")
assert(model.tabs[3].pages[1][2] == fields.ota, "old icons should be on the first Interface page")
model.edit(fields.ota, true)
assert(not wg.OtaIcons, "changing a draft must leave the current artwork untouched")
assert(not fields.bloom and not fields.treeradius and not fields.laser)
assert(fields.shadows.value == 0 and fields.vsync.value == -2)
assert(fields.ally.value and fields.allyair.value and not fields.allyground.value)
model.edit(fields.preset, #fields.preset.choices)
assert(fields.water.value == 4 and fields.decals.value == true)
model.edit(fields.speed, 28)
model.edit(fields.ally, true)
model.edit(fields.allyair, false)
model.edit(fields.icons, 120)
assert(writes == 0 and next(commands) == nil)
model.apply()
assert(wg.OtaIcons, "applying the icon choice must update the HUD")
assert(prefs.ScrollWheelSpeed == -28 and prefs.VSync == -2)
assert(prefs.MiniMapUnitSize == 3 and commands["minimap unitsize 3"])
assert(wg.defrange.enabled.ally.ground and not wg.defrange.enabled.ally.air)
assert(wg.defrange.enabled.enemy.ground)
assert(not prefs.TreeRadius and not prefs.GroundScarAlphaFade)

-- Exercise the widget itself with the mouse and keyboard.
load("gui_options.lua")
local presets = {}
for i=1,10 do presets["User "..i] = {version=2, particles=i*500} end
widget:SetConfigData({customPresets=presets})
widget:Initialize()
local function click(name)
    local pos = assert(labels[name], "missing control " .. name)
    local x, y = math.floor(pos[1]), math.floor(pos[2])
    assert(widget:MousePress(x, y, 1))
    widget:MouseRelease(x, y, 1)
    widget:DrawScreen()
end
local function changeSettings()
    local x, y = left + 224*scale, labels[fields.scale.name][2]
    local target = left + 431*scale
    assert(widget:MousePress(x, y, 1))
    widget:MouseMove(target, y, target-x, 0, 1)
    widget:DrawScreen()
    assert(labels["105%"], "panel scale should change during the drag")
    widget:MouseRelease(target, y, 1)
    click(fields.bars.name)
end
wg.options.toggle(true)
widget:DrawScreen()
widget:DrawScreen()
assert(lists == 1, "idle settings must reuse the display list")
local previous = writes
-- Dropdown and detail navigation must never write the draft to the engine.
click(fields.preset.name)
assert(labels.Fast and not labels["User 9"])
for i=1,10 do widget:MouseWheel(false) end
widget:DrawScreen()
assert(labels["User 9"] and not labels.Fast, "the long preset list should scroll")
assert(widget:KeyPress(27, {}) and wg.options.isvisible(), "Escape closes only the open dropdown")
widget:DrawScreen()
click(fields.preset.name)
click("Fast")
assert(labels.Fast and not labels.Balanced, "the preset menu should close after selection")
for _, size in ipairs({{1024, 576}, {1280, 960}, {1920, 1080}}) do
    width, height = unpack(size)
    widget:ViewResize()
    widget:DrawScreen()
    local spacing = labels[fields.preset.name][2] - labels[fields.scale.name][2]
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
click("Quick")
assert(writes == previous)
changeSettings()
assert(visible and writes == previous, "draft wrote settings")
click("Cancel")
assert(not wg.options.isvisible() and visible and writes == previous)
wg.options.toggle(true)
widget:DrawScreen()
changeSettings()
click("Apply")
assert(not visible and prefs.TechaHUDScale == 1.05 and resized == 1)
assert(not wg.options.isvisible())
wg.options.toggle()
widget:KeyPress(27, {})
assert(not wg.options.isvisible())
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
