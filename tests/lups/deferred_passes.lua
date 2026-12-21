-- Run the pass controller even when both lighting widgets start disabled.
local wg, widget, removed = {}, {}, false
local calls, mapSource, localSource = {}, nil, nil
local handler = {
    widgets = {}, knownWidgets = {},
    DrawGroundDeferredList = {}, DrawUnitsPostDeferredList = {}, DrawFeaturesPostDeferredList = {},
    RemoveWidget = function() removed = true end,
}
local spring = {
    GetConfigInt = function() return 1 end,
    SetDrawGroundDeferred = function(on, ...)
        assert(select("#", ...) == 0) -- Leave forward rendering alone.
        calls[#calls + 1] = "map " .. tostring(on)
    end,
    SetDrawModelsDeferred = function(units, features, ...)
        assert(units == features and select("#", ...) == 0)
        calls[#calls + 1] = "models " .. tostring(units)
    end,
}
local vfs = {
    MAP = "m",
    DirList = function(dir, _, mode)
        assert(mode == "m")
        return dir == "LuaRules" and mapSource and {"map.lua"} or {}
    end,
    LoadFile = function(_, mode)
        if mode == "m" then return mapSource end
        return localSource
    end,
}
local env = setmetatable({
    WG = wg, widget = widget, widgetHandler = handler, VFS = vfs, Spring = spring,
}, {__index = _G})
local function run()
    setfenv(assert(loadfile("luaui/widgets/gfx_deferred_passes.lua")), env)()
    widget:Initialize()
    if not removed then widget:Update() end
end
local function check(on)
    assert(#calls == 2 and calls[1] == "map " .. tostring(on) and calls[2] == "models " .. tostring(on))
    calls = {}
end
run()
check(false)
widget:Update()
assert(#calls == 0)
wg.deferredLightsActive = true
widget:Update()
check(true)
handler.DrawGroundDeferredList = {true}
wg.deferredLightsActive = false
widget:Update()
assert(#calls == 0)
handler.DrawGroundDeferredList = {}
widget:Update()
check(false)
localSource = 'gl.Texture("$model_gbuffer_normtex")'
handler.widgets[1] = {whInfo = {name = "custom"}}
handler.knownWidgets.custom = {filename = "custom.lua", fromZip = false}
widget:Update()
check(true)
handler.widgets[1] = nil
widget:Update()
check(false)
widget:Shutdown()
check(true)
mapSource = 'gl.Texture("$map_gb_zvaltex")'
run()
assert(removed and #calls == 0)
print("Idle deferred passes, consumers and shutdown passed")
