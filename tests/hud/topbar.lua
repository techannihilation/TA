-- Run with lua5.1 tests/hud/topbar.lua from the game root.
local function noop() end
local function exercise(useTexture)
    local widget, WG = {}, {}
    local mx, my, width, scale = 0, 0, 1024, 1
    local wind, stock, share, coms = 5, 21000, 0.5, 1
    local angles, labels, live, warmed = {}, {}, {}, {}
    local batching, submissions = false, 0
    local function allocate()
        local id = {}
        live[id] = true
        return id
    end
    local function release(id) assert(live[id]) live[id] = nil end
    local gl = setmetatable({
        GetViewSizes = function() return width, 576 end,
        GetTextWidth = function(s) return #s * 0.57 end,
        BeginText = function() assert(not batching) batching = true end,
        EndText = function() assert(batching) batching, submissions = false, submissions + 1 end,
        Text = function(s)
            assert(batching, "unbatched top bar label")
            labels[s] = (labels[s] or 0) + 1
        end,
        Rotate = function(a) angles[#angles+1] = a end,
        TextureInfo = function(t) warmed[t] = true end,
        Texture = function(t) assert(not t or warmed[t] or live[t]) end,
        CreateList = function(fn, ...) fn(...) return allocate() end,
        DeleteList = release,
        CallList = function(id) assert(live[id]) end,
        CreateTexture = allocate,
        DeleteTexture = release,
        RenderToTexture = useTexture and function(id, fn, ...)
            assert(live[id])
            fn(...)
        end or false,
    }, {__index = function() return noop end})
    local env = setmetatable({
        widget = widget, WG = WG, GL = {}, gl = gl, LUAUI_DIRNAME = "LuaUI/",
        Game = {windMin = 1, windMax = 15},
        Spring = setmetatable({
            GetGameFrame = function() return 0 end,
            GetConfigFloat = function(key, default) return key == "TechaHUDScale" and scale or default end,
            GetMouseState = function() return mx, my end,
            GetModOptions = function() return {} end,
            GetWind = function() return 0, 0, 0, wind end,
            GetAllyTeamList = function() return {0} end,
            GetMyAllyTeamID = function() return 0 end,
            GetTeamList = function() return {0} end,
            GetTeamUnitDefCount = function() return coms end,
            GetTeamResources = function(_, key)
                if key == "metal" then return stock, 60000, 0, 1, 0, share end
                return 1300, 3000, 1, 2, 0, 1
            end,
            SetShareLevel = function(key, n) assert(key == "metal") share = n end,
        }, {__index = function() return noop end}),
        VFS = {},
    }, {__index = _G})
    env.VFS.Include = function(path)
        if path:find("Classic.lua") then
            return setfenv(assert(loadfile("luaui/widgets/Include/Classic.lua")), env)()
        end
        return {[10] = true}
    end
    setfenv(assert(loadfile("luaui/widgets/gui_top_bar.lua")), env)()
    widget:Initialize()
    assert(not labels.Wind, "no offscreen drawing during initialization")
    widget:DrawScreen()
    assert(labels["21k"] and labels["1,300"] and labels["3k"])
    assert(not batching and submissions == 2, "one text batch per top bar panel")
    stock, wind = stock + 1, wind + 0.04
    for frame = 1, 50 do
        widget:GameFrame(frame)
        widget:Update(1/30)
        widget:DrawScreen()
    end
    assert(labels.Wind == 1 and labels.Quit == 1, "unchanged labels and bar width should be reused")
    assert(angles[1] ~= angles[#angles], "cached wind readout froze the rotor")
    stock, coms = 22000, 3
    widget:UnitCreated(5, 10)
    widget:Update(0)
    widget:DrawScreen()
    assert(labels.Wind == 2 and labels.Quit == 1 and labels["22k"] and labels["3"])
    assert(not batching and submissions == 3, "economy refresh should submit only the readouts")

    mx, my = 390.5, 552
    widget:DrawScreen()
    assert(widget:MousePress(mx, my, 1))
    for i = 1, 10 do
        widget:MouseMove(mx + i)
        widget:DrawScreen()
    end
    assert(labels.Wind == 3 and share > 0.5, "dragging should move the pin without repainting the strip")
    widget:MouseRelease(427.25, my, 1)
    mx, my = 0, 0
    widget:DrawScreen()
    assert(share == 0.75 and labels.Wind == 4)

    width = 1200
    widget:ViewResize()
    widget:DrawScreen()
    assert(labels.Wind == 5 and labels.Quit == 2 and WG.topbar.IsMenuAt(1190, 560))
    -- At minimum scale the share pin is only two pixels wide. A grab
    -- inside the expanded hit target should still drag it normally.
    scale = 0.50
    widget:ViewResize()
    widget:DrawScreen()
    local x = WG.topbar.GetPosition()[1] + 27 * scale
    mx, my = x + 0.75 * 147 * scale + 3, 564
    assert(widget:MousePress(mx, my, 1))
    widget:MouseRelease(x + 0.25 * 147 * scale, my, 1)
    assert(math.abs(share - 0.25) < 0.0001)
    assert(widget:MousePress(1194, 570, 1))
    assert(widget:IsAbove(5, 5), "Quit dialog did not open")
    assert(widget:MousePress(5, 5, 1))
    assert(widget:IsAbove(5, 5), "outside click closed Quit")
    -- Drag from the Quit button itself. Only a left click on the moved
    -- Cancel button should dismiss the dialog.
    assert(widget:MousePress(650, 276, 2))
    widget:MouseMove(850, 376)
    widget:MouseRelease(850, 376, 2)
    assert(widget:IsAbove(5, 5))
    assert(widget:MousePress(550, 276, 1) and widget:IsAbove(5, 5))
    assert(widget:MousePress(750, 376, 1) and not widget:IsAbove(5, 5))
    assert(widget:MousePress(1194, 570, 1))
    assert(widget:KeyPress(27) and not widget:IsAbove(5, 5))
    widget:Shutdown()
    assert(not next(live), "top bar leaked a texture or list")
end
exercise(true)
exercise(false)
print("Classic top bar checks passed")
