-- Widget Selector, based on the selector by Dave Rodgers, jK and Bluestone.
-- Copyright (C) 2007. Licensed under the GNU GPL, v2 or later.
function widget:GetInfo()
    return {
        name = "Widget Selector",
        desc = "Browse, search and manage game and user widgets with F11",
        author = "trepan, jK, Bluestone, TechA contributors",
        license = "GNU GPL, v2 or later",
        layer = -math.huge,
        handler = true,
        enabled = true,
    }
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local closeButton = VFS.Include("LuaUI/Widgets/Include/CloseButton.lua")
local color, rect = gl.Color, gl.Rect
local floor, min, max = math.floor, math.min, math.max
local WIDTH, HEADER, TOOLBAR, ROW, FOOTER = 720, 42, 36, 28, 50
local OVERHEAD = HEADER+TOOLBAR+FOOTER
local PAD, DESC, SEARCH = 16, 252, 390
local MIN_ROWS = 7
local tabs = {"All", "Enabled", "Disabled", "Game", "User"}
local keys = {}
for _, name in ipairs({"f11", "esc", "f", "backspace", "enter", "pageup", "pagedown", "home", "end"}) do
    keys[name] = Spring.GetKeyCode(name)
end

local show, showApi, focused, confirming = false, false, false, false
local selected, query, first, preferredRows = "All", "", 1, 14
local catalog, knownCount, matches, counts
local left, bottom, scale, height, rows, maxRows
local boxes, pressed, scrollGrab
local window, dirty, initialized = {}, true, false
local position = ui.WindowDrag()

local function clamp(n, low, high)
    return max(low, min(n, high))
end

-- Keep the source text for matching and tooltips. Clip only the display
-- string and leave the last UTF-8 character intact.
local function shorten(s, size, width)
    if ui.Width(s, size) <= width then return s end
    local low, high = 0, #s
    while low < high do
        local mid = floor((low+high+1)/2)
        if ui.Width(s:sub(1, mid) .. "...", size) <= width then
            low = mid
        else
            high = mid-1
        end
    end
    while low > 0 and s:find("^[\128-\191]", low+1) do low = low-1 end
    return s:sub(1, low) .. "..."
end

local function buildCatalog()
    catalog = {}
    knownCount = widgetHandler.knownCount
    for name, info in pairs(widgetHandler.knownWidgets) do
        if name ~= "Widget Selector" and (showApi or name ~= "BG color") then
            local desc = info.desc:gsub("\255...", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
            if desc == "" then desc = info.basename end
            catalog[#catalog+1] = {
                name = name, info = info, desc = desc,
                source = info.fromZip and "Game" or "User",
                key = name:lower(),
                search = table.concat({name, desc, info.basename, info.author}, " "):lower(),
                title = shorten(name, 15.5, DESC-(info.fromZip and 58 or 95)),
                summary = shorten(desc, 14, WIDTH-DESC-2*PAD),
            }
        end
    end
    table.sort(catalog, function(a, b)
        if a.name == "Widget Profiler" or b.name == "Widget Profiler" then
            return a.name ~= b.name and a.name == "Widget Profiler"
        end
        if a.source ~= b.source then return a.source == "Game" end
        return a.key < b.key
    end)
end

-- Some widgets are enabled in the config but only run in specific matches.
local function state(entry)
    if entry.info.active then return "Active" end
    if (widgetHandler.orderList[entry.name] or 0) > 0 then return "Inactive" end
    return "Disabled"
end

local function setFirst(index)
    local nextFirst = clamp(index, 1, max(1, #matches-rows+1))
    if nextFirst ~= first then first, dirty = nextFirst, true end
end

local function layout()
    local w, h = gl.GetViewSizes()
    scale = min(w/(WIDTH+32), h/(OVERHEAD+ROW*MIN_ROWS+60), max(1, ui.BaseScale(w, h)*0.68))
    maxRows = max(MIN_ROWS, floor((h/scale-OVERHEAD-60)/ROW))
    rows = clamp(preferredRows, MIN_ROWS, maxRows)
    -- Keep the search field and tabs still while filtering down to a few results.
    local top = floor((h+(OVERHEAD+rows*ROW)*scale)/2)
    height = OVERHEAD+min(rows, max(3, #matches))*ROW
    left, bottom = floor((w-WIDTH*scale)/2), top-math.ceil(height*scale)
    position:SetBounds(w, h, left, bottom, left+WIDTH*scale, top)
    scrollGrab, dirty = nil, true
    setFirst(first)
end

local function filter(reset)
    if not catalog or knownCount ~= widgetHandler.knownCount then buildCatalog() end
    widgetHandler.knownChanged = false
    counts = {All=0, Enabled=0, Disabled=0, Game=0, User=0}
    matches = {}
    local needle = query:lower()
    for _, entry in ipairs(catalog) do
        entry.state = state(entry)
        if entry.search:find(needle, 1, true) then
            local group = entry.state == "Disabled" and "Disabled" or "Enabled"
            counts.All = counts.All+1
            counts[group] = counts[group]+1
            counts[entry.source] = counts[entry.source]+1
            if selected == "All" or selected == group or selected == entry.source then
                matches[#matches+1] = entry
            end
        end
    end
    if reset then first = 1 end
    layout()
end

function widget:ViewResize()
    if not show then return end
    position:Stop()
    pressed = nil
    layout()
end

local function focus(on)
    if focused == on then return end
    if on then
        if Spring.IsUserWriting() then return end
        Spring.SDLStartTextInput()
    elseif not Spring.IsUserWriting() then
        Spring.SDLStopTextInput()
    end
    focused, dirty = on, true
end

local windowCallIns = {"DrawScreen", "IsAbove", "GetTooltip", "MousePress", "MouseWheel", "TextInput"}
local function setVisible(on)
    show = on
    if show then
        filter(false)
    else
        focus(false)
        position:Stop()
        pressed, scrollGrab, confirming = nil, nil, false
        catalog, matches, boxes = nil, nil, nil
        ui.Release(window)
    end
    for _, name in ipairs(windowCallIns) do
        if show then
            widgetHandler:UpdateWidgetCallIn(name, widget)
        else
            widgetHandler:RemoveWidgetCallIn(name, widget)
        end
    end
end

function widget:Initialize()
    Spring.SendCommands("unbindkeyset f11")
    initialized = true
    setVisible(show)
end

function widget:Shutdown()
    focus(false)
    ui.Release(window)
    Spring.SendCommands("bind f11 luaui selector")
end

function widget:GetConfigData()
    return {rows = preferredRows, show = show}
end

function widget:SetConfigData(data)
    preferredRows = data.rows or preferredRows
    show = data.show == true
    if initialized then setVisible(show) end
end

-- Register the exact painted bounds. Mouse handling uses the same local
-- coordinates regardless of resolution, scrolling and window position.
local function box(x1, y1, x2, y2, action, item)
    boxes[#boxes+1] = {x1, y1, x2, y2, action=action, item=item}
end

local function hit(x, y)
    if not boxes then return end
    for i = #boxes, 1, -1 do
        local b = boxes[i]
        if x >= b[1] and x < b[3] and y >= b[2] and y < b[4] then return b end
    end
end

local function label(s, x, y, size, tint, align)
    ui.Text(s, x, ui.TextBaseline(y, size), size, align or "xn", tint or ui.text)
end

local function button(action, caption, x1, x2, tint)
    ui.Button(x1, 10, x2, FOOTER-10)
    label(caption, (x1+x2)/2, FOOTER/2, 15, tint, "cxn")
    box(x1, 10, x2, FOOTER-10, action)
end

local function magnifier(x, y)
    for i = 0, 15 do
        local a = i*math.pi/8
        local dx, dy = math.cos(a), math.sin(a)
        gl.Vertex(x+dx*4, y+dy*4)
        gl.Vertex(x+dx*5.5, y+dy*5.5)
    end
    gl.Vertex(x+4, y)
    gl.Vertex(x+5.5, y)
end

local function drawSearch()
    local x, right, y = SEARCH, WIDTH-HEADER-12, height-HEADER/2
    box(x, y-13, right, y+13, "search")
    if focused then color(ui.accent) else color(0.30, 0.34, 0.36, 1) end
    rect(x, y-13, right, y+13)
    color(0.063, 0.078, 0.086, 1)
    rect(x+1, y-12, right-1, y+12)
    color(focused and ui.accent or ui.muted)
    gl.BeginEnd(GL.TRIANGLE_STRIP, magnifier, x+13, y+1)
    gl.Shape(GL.TRIANGLE_STRIP, {
        {v={x+16,y-3}}, {v={x+17,y-2}}, {v={x+21,y-8}}, {v={x+22,y-7}},
    })
    local textX = x+29
    if query ~= "" then
        local visible = query
        while ui.Width(visible, 15) > right-textX-29 do
            visible = visible:gsub("^.[\128-\191]*", "")
        end
        label(visible, textX, y, 15)
        textX = textX+ui.Width(visible, 15)
        box(right-26, y-13, right, y+13, "clear")
        gl.Shape(GL.LINES, {
            {v={right-17,y-4}}, {v={right-9,y+4}}, {v={right-17,y+4}}, {v={right-9,y-4}},
        })
    elseif not focused then
        label("Search widgets", textX, y, 15, ui.muted)
        label("Ctrl+F", right-9, y, 13, ui.muted, "rxn")
    end
    if focused then
        color(ui.accent)
        rect(textX+1, y-7, textX+2, y+7)
    end
end

local function drawToolbar()
    local top = height-HEADER
    local y = top-TOOLBAR/2
    color(0.115, 0.14, 0.155, 1)
    rect(1, top-TOOLBAR, WIDTH-1, top-1)
    local x = 1
    for i, tab in ipairs(tabs) do
        local current = selected == tab
        local w = ui.Width(tab, 15)+58
        if current then
            color(0.21, 0.21, 0.19, 1)
            rect(x, top-TOOLBAR, x+w, top-1)
            color(ui.accent)
            rect(x, top-TOOLBAR, x+w, top-TOOLBAR+2)
        end
        if i == 4 then
            color(0.26, 0.29, 0.30, 1)
            rect(x, y-8, x+1/scale, y+8)
        end
        local tint = current and ui.accent or ui.muted
        label(tab, x+PAD, y, 15, tint)
        label(counts[tab], x+w-25, y, 13.5, current and ui.accent or ui.muted, "cxn")
        box(x, top-TOOLBAR, x+w, top, "tab", tab)
        x = x+w
    end
    if #matches < rows then return end
    x = WIDTH-69
    label(rows .. " rows", x, y, 14, ui.muted, "cxn")
    for step = -1, 1, 2 do
        local bx = x+step*43
        local allowed = step < 0 and rows > MIN_ROWS or step > 0 and rows < min(maxRows, #matches)
        if allowed then
            ui.Button(bx-10, y-10, bx+10, y+10)
            box(bx-10, y-10, bx+10, y+10, "resize", step)
            color(ui.text)
        else
            color(0.34, 0.37, 0.39, 1)
        end
        rect(bx-4.5, y-0.8, bx+4.5, y+0.8)
        if step > 0 then rect(bx-0.8, y-4.5, bx+0.8, y+4.5) end
    end
end

local function checkbox(x, y, status)
    if status == "Disabled" then
        color(0.37, 0.42, 0.45, 1)
        rect(x-7, y-7, x+7, y+7)
        color(0.065, 0.08, 0.09, 1)
        rect(x-6, y-6, x+6, y+6)
    elseif status == "Inactive" then
        color(ui.accent)
        rect(x-7, y-7, x+7, y+7)
        color(0.21, 0.19, 0.15, 1)
        rect(x-6, y-6, x+6, y+6)
        color(ui.accent)
        rect(x-3, y-3, x-1, y+3)
        rect(x+1, y-3, x+3, y+3)
    else
        color(ui.accent)
        rect(x-7, y-7, x+7, y+7)
        color(0.06, 0.08, 0.09, 1)
        gl.Shape(GL.TRIANGLE_STRIP, {
            {v={x-5,y}}, {v={x-4,y+1.5}}, {v={x-1.5,y-4}},
            {v={x-1.5,y-1}}, {v={x+5,y+2.5}}, {v={x+4,y+4}},
        })
    end
end

local function scrollbar()
    local track = rows*ROW-8
    local thumb = max(24, track*rows/#matches)
    local travel = track-thumb
    local y = FOOTER+4+track-thumb-travel*(first-1)/(#matches-rows)
    return y, thumb, travel
end

local function drawRows()
    local top = height-HEADER-TOOLBAR
    if #matches == 0 then
        local y = (FOOTER+top)/2
        label("No matching widgets", WIDTH/2, y+11, 18, ui.text, "cxn")
        label("Show all widgets", WIDTH/2, y-14, 15, ui.accent, "cxn")
        box(WIDTH/2-68, y-26, WIDTH/2+68, y-2, "all")
    end
    for i = first, min(#matches, first+rows-1) do
        local entry = matches[i]
        local y = top-ROW/2
        box(1, top-ROW, WIDTH-14, top, "widget", entry)
        if i > first then
            color(0.15, 0.17, 0.18, 1)
            rect(PAD, top, WIDTH-2*PAD, top+1/scale)
        end
        checkbox(PAD+7, y, entry.state)
        label(entry.title, PAD+24, y, 15.5, entry.state == "Disabled" and ui.muted or ui.text)
        if not entry.info.fromZip then
            label("User", DESC-15, y, 13, ui.accent, "rxn")
        end
        label(entry.summary, DESC, y, 14, ui.muted)
        top = top-ROW
    end
    if #matches > rows then
        local y, thumb = scrollbar()
        color(0.17, 0.20, 0.21, 1)
        rect(WIDTH-9, FOOTER+4, WIDTH-5, FOOTER+rows*ROW-4)
        color(ui.accent)
        rect(WIDTH-9, y, WIDTH-5, y+thumb)
        box(WIDTH-14, FOOTER, WIDTH, FOOTER+rows*ROW, "scroll")
    end
end

local function drawFooter()
    color(0.115, 0.14, 0.155, 1)
    rect(1, 1, WIDTH-1, FOOTER)
    color(0.25, 0.28, 0.29, 1)
    rect(1, FOOTER, WIDTH-1, FOOTER+1/scale)
    if confirming then
        label("Reset all widgets to their defaults?", PAD, 33, 15.5, ui.accent)
        label("This clears saved widget settings and reloads LuaUI.", PAD, 16, 13.5, ui.muted)
        button("confirm", "Reset LuaUI", WIDTH-262, WIDTH-144, ui.red)
        button("cancel", "Cancel", WIDTH-134, WIDTH-PAD)
    else
        local range = #matches > rows and first .. " - " .. min(#matches, first+rows-1) .. " of " or ""
        label(range .. #matches .. (#matches == 1 and " widget" or " widgets"), PAD, 33, 15)
        label("LMB  Toggle       MMB  Lower       RMB  Raise", PAD, 16, 13, ui.muted)
        button("reload", "Reload LuaUI", WIDTH-262, WIDTH-144)
        button("reset", "Factory Reset", WIDTH-134, WIDTH-PAD, ui.red)
    end
end

local function paint()
    boxes = {}
    gl.PushMatrix()
    gl.Scale(scale, scale, 1)
    ui.BeginText()
    ui.Dialog(0, 0, WIDTH, height, "Widget Selector")
    box(WIDTH-HEADER, height-HEADER, WIDTH, height, "close")
    drawSearch()
    drawToolbar()
    drawRows()
    drawFooter()
    ui.EndText()
    gl.PopMatrix()
    color(1, 1, 1, 1)
end

local function localPoint(x, y)
    return (x-left-position.x)/scale, (y-bottom-position.y)/scale
end

function widget:DrawScreen()
    if not show or Spring.IsGUIHidden() then
        focus(false)
        return
    end
    if focused and Spring.IsUserWriting() then focus(false) end
    -- Commands and Options can change widget state while the selector is open.
    if widgetHandler.knownChanged then filter(false) end
    if dirty then
        ui.Cache(window, paint, 0, 0, math.ceil(WIDTH*scale), math.ceil(height*scale))
        dirty = false
    end
    gl.PushMatrix()
    gl.Translate(left+position.x, bottom+position.y, 0)
    ui.DrawCached(window)
    local b = hit(localPoint(Spring.GetMouseState()))
    if b and not scrollGrab and not position.grabX then
        gl.Scale(scale, scale, 1)
        if b.action == "close" then
            closeButton.Draw(WIDTH, height, HEADER)
        else
            color(1, 0.90, 0.74, 0.075)
            rect(b[1], b[2], b[3], b[4])
            if b.action == "widget" then
                color(ui.accent)
                rect(1, b[2], 3, b[4])
            end
            color(1, 1, 1, 1)
        end
    end
    gl.PopMatrix()
end

function widget:IsAbove(x, y)
    return show and not Spring.IsGUIHidden() and position:Contains(x, y)
end

function widget:GetTooltip(x, y)
    local b = hit(localPoint(x, y))
    if b and b.action == "widget" then
        local e = b.item
        local status = e.state == "Inactive" and "Enabled, currently inactive" or e.state
        return e.name .. "  (" .. status .. ")\n" .. e.desc .. "\n" ..
            e.source .. " widget   " .. e.info.basename .. "\n" .. e.info.author
    end
    return "Widget Selector\nMiddle-drag to move the window.\nCtrl+F to search. F11 to close."
end

function widget:MouseWheel(up)
    if not self:IsAbove(Spring.GetMouseState()) then return false end
    local alt, ctrl, meta, shift = Spring.GetModKeyState()
    if alt or meta then return false end
    local step = shift and 4 or ctrl and 1 or 2
    setFirst(first + (up and -step or step))
    return true
end

function widget:MousePress(x, y, button)
    if not self:IsAbove(x, y) then
        focus(false)
        if confirming then confirming, dirty = false, true end
        return false
    end
    if pressed or scrollGrab then return true end
    local lx, ly = localPoint(x, y)
    local b = hit(lx, ly)
    local action = b and b.action
    if confirming and action ~= "confirm" and action ~= "cancel" then
        confirming, dirty = false, true
    end
    focus(button == 1 and (action == "search" or action == "clear"))
    if button == 1 and action == "scroll" then
        local low, size = scrollbar()
        if ly < low then
            setFirst(first+rows)
        elseif ly > low+size then
            setFirst(first-rows)
        else
            scrollGrab = ly-low
        end
    else
        pressed = {button=button, action=action, item=b and b.item, x=x, y=y}
        if button == 2 then position:Start(x, y) end
    end
    return true
end

function widget:MouseMove(x, y)
    if scrollGrab then
        local _, ly = localPoint(x, y)
        local _, _, travel = scrollbar()
        local progress = 1-(ly-scrollGrab-FOOTER-4)/travel
        setFirst(1+floor(progress*(#matches-rows)+0.5))
    elseif position.grabX then
        -- A middle click lowers a widget. A drag moves only the window.
        if pressed.dragged or math.abs(x-pressed.x)+math.abs(y-pressed.y) > 4 then
            pressed.dragged = true
            position:Move(x, y)
        end
    end
    return true
end

local function changeWidget(entry, button)
    if button == 1 then
        widgetHandler:ToggleWidget(entry.name)
    elseif button == 2 or button == 3 then
        local target = widgetHandler:FindWidget(entry.name)
        if not target then return end
        if button == 2 then widgetHandler:LowerWidget(target) else widgetHandler:RaiseWidget(target) end
        widgetHandler:SaveConfigData()
    end
end

local function activate(action, item)
    if action == "close" then
        setVisible(false)
    elseif action == "tab" then
        selected = item
        filter(true)
    elseif action == "resize" then
        preferredRows = rows+item
        widget:ViewResize()
    elseif action == "all" or action == "clear" then
        if action == "all" then selected = "All" end
        query = ""
        filter(true)
    elseif action == "reload" then
        Spring.SendCommands("luarules reloadluaui")
    elseif action == "reset" then
        confirming, dirty = true, true
    elseif action == "cancel" then
        confirming, dirty = false, true
    elseif action == "confirm" and confirming then
        confirming, dirty = false, true
        Spring.SendCommands("luaui factoryreset")
    end
end

function widget:MouseRelease(x, y, button)
    if button == 1 then scrollGrab = nil end
    if not pressed or pressed.button ~= button then return -1 end
    local p = pressed
    pressed = nil
    position:Stop()
    if p.dragged or not self:IsAbove(x, y) then return -1 end
    local b = hit(localPoint(x, y))
    if not b or p.action ~= b.action or p.item ~= b.item then return -1 end
    if b.action == "widget" then
        changeWidget(b.item, button)
    elseif button == 1 then
        activate(b.action, b.item)
    end
    return -1
end

function widget:TextInput(text)
    if not focused or Spring.IsUserWriting() then return false end
    text = text:gsub("%c", "")
    if text ~= "" and #query+#text <= 96 then
        query = query .. text
        filter(true)
    end
    return true
end

function widget:KeyPress(key, mods, isRepeat)
    if key == keys.f11 and not (mods.ctrl or mods.alt or mods.meta or mods.shift) then
        if not isRepeat then setVisible(not show) end
        return true
    end
    if not show or Spring.IsGUIHidden() then return false end
    if key == keys.esc then
        if confirming then
            confirming, dirty = false, true
        elseif focused then
            focus(false)
        else
            setVisible(false)
        end
    elseif mods.ctrl and key == keys.f then
        confirming = false
        focus(true)
    elseif key == keys.pageup or key == keys.pagedown then
        setFirst(first+(key == keys.pageup and -rows or rows))
    elseif focused then
        if key == keys.backspace then
            query = mods.ctrl and "" or query:gsub(".[\128-\191]*$", "", 1)
            filter(true)
        elseif key == keys.enter then
            focus(false)
        elseif key == keys.home or key == keys["end"] then
            setFirst(key == keys.home and 1 or #matches)
        end
    else
        return false
    end
    return true
end

function widget:TextCommand(command)
    if command == "factoryreset" or command == "reset" then
        widgetHandler.blankOutConfig = true
        Spring.SendCommands("luarules reloadluaui")
        return true
    elseif command == "showapiwidgets" then
        showApi = not showApi
        if show then
            buildCatalog()
            filter(true)
        end
        Spring.Echo(showApi and "API widgets shown" or "API widgets hidden")
        return true
    end
end
