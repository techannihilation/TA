function widget:GetInfo()
    return {
        name = "Options",
        desc = "Classic HUD, graphics, sound and game preferences",
        author = "Floris, TechA contributors",
        layer = -100000,
        enabled = true,
        handler = true,
    }
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local collect = VFS.Include("LuaUI/Widgets/Include/ClassicSettings.lua")
local color, rect, text = gl.Color, gl.Rect, ui.Text
local max, min, floor = math.max, math.min, math.floor
local WIDTH, HEADER, FOOTER, ROW = 492, 28, 32, 23
local TITLE, SUBHEADER, CHOICE = 68, 22, 20
local TOP_OFFSET = 138 -- balance the short Quick page and the longest detail page
local PAD, MARGIN = 3, 12
local TRACK_LEFT, TRACK_RIGHT, RIGHT = 214, 430, WIDTH-MARGIN
local customPresets = {}
local draft, tab, page, popup, pressed, drag
local width, height, left, bottom, scale, rows, panelHeight
local hitboxes = {}
local window, dirty = {}, true

local function box(x1, y1, x2, y2, action, data)
    local b = {x1, y1, x2, y2, action=action, data=data}
    hitboxes[#hitboxes+1] = b
    return b
end

-- Keep the tab strip in place when changing between short and tall pages.
local function layout()
    dirty = true
    local pages = draft.tabs[tab].pages
    rows = pages[page]
    local sub = #pages > 1 and SUBHEADER or 0
    panelHeight = HEADER + sub + #rows * ROW + 2*PAD + FOOTER
    left = floor((width-WIDTH*scale)/2)
    bottom = floor(height/2 + (TOP_OFFSET-panelHeight)*scale)
    hitboxes = {}
    local top = panelHeight - HEADER
    local tabWidth = (WIDTH - HEADER - TITLE) / #draft.tabs
    for i = 1, #draft.tabs do
        box(TITLE + (i-1)*tabWidth, top, TITLE + i*tabWidth, panelHeight, "tab", i)
    end
    box(WIDTH-HEADER, top, WIDTH, panelHeight, "cancel")
    if sub > 0 then
        local w = WIDTH / #pages
        for i = 1, #pages do
            box((i-1)*w, top-sub, i*w, top, "page", i)
        end
        top = top - sub
    end
    for i, field in ipairs(rows) do
        local y = top - PAD - i*ROW
        box(5, y, WIDTH-5, y+ROW, "field", field)
    end
    box(RIGHT-134, 5, RIGHT-70, FOOTER-5, "cancel")
    box(RIGHT-64, 5, RIGHT, FOOTER-5, "apply")

    -- Open towards the roomier edge. Long lists scroll within the window,
    -- leaving the selected value visible and all choices reachable.
    if popup then
        local count = #popup.field.choices
        local below = popup.anchor - 10
        local above = panelHeight - popup.anchor - 10
        local n = min(count, 7, floor((max(above, below)-3) / CHOICE))
        local first = popup.first or (popup.selected - floor(n/2))
        popup.first = max(1, min(first, count - n + 1))
        popup.top = below >= n*CHOICE + 3 and below or popup.anchor + 10 + n*CHOICE
        popup.start = #hitboxes + 1
        for i = 1, n do
            local y = popup.top - CHOICE*i
            box(TRACK_LEFT, y, RIGHT, y+CHOICE, "choice", popup.first + i - 1)
        end
    end
end

function widget:ViewResize()
    width, height = gl.GetViewSizes()
    scale = ui.Scale(width, height)
    if draft then
        drag, pressed, popup = nil, nil, nil
        layout()
    end
end

function widget:FontsChanged()
    dirty = true
end

-- No Update callback. While closed, leave the draw and pointer hit-test
-- lists completely. The config snapshot is created only on demand.
local function toggle(state)
    if state == nil then state = not draft end
    if state == (draft ~= nil) then return end
    drag, pressed, popup = nil, nil, nil
    if state then
        draft = collect(widgetHandler, WG, customPresets)
        tab, page = 1, 1
        widget:ViewResize()
        widgetHandler:UpdateWidgetCallIn("DrawScreen", widget)
        widgetHandler:UpdateWidgetCallIn("IsAbove", widget)
    else
        draft, rows, hitboxes = nil, nil, {}
        widgetHandler:RemoveWidgetCallIn("DrawScreen", widget)
        widgetHandler:RemoveWidgetCallIn("IsAbove", widget)
        ui.Release(window)
    end
end

local function apply()
    local pending = draft
    -- Close first. Window or widget changes can resize the HUD synchronously.
    toggle(false)
    pending.apply()
end

local function localPoint(x, y)
    return (x - left) / scale, (y - bottom) / scale
end

local function hit(x, y)
    for i = #hitboxes, popup and popup.start or 1, -1 do
        local b = hitboxes[i]
        if x >= b[1] and x <= b[3] and y >= b[2] and y <= b[4] then return b end
    end
end

local function label(s, x, y, size, align, tint)
    color(tint or ui.text)
    text(s, x, y, size, align or "v")
end

local function optionLabel(field)
    for _, choice in ipairs(field.choices) do
        if choice[1] == field.value then return choice[2] end
    end
    return "Custom"
end

local function drawRow(field, y)
    local limit = TRACK_LEFT - 2*MARGIN
    label(field.name, MARGIN, y, min(13.5, limit/max(1,ui.Width(field.name,1))))
    local v = field.value
    if field.choices then
        color(0.28, 0.32, 0.34, 1)
        rect(TRACK_LEFT, y-9, RIGHT, y+9)
        color(0.13, 0.16, 0.18, 1)
        rect(TRACK_LEFT+1, y-8, RIGHT-1, y+8)
        local title = optionLabel(field)
        label(title, TRACK_LEFT+7, y, min(13.5, (RIGHT-TRACK_LEFT-28)/max(1,ui.Width(title,1))))
        color(ui.muted)
        gl.Shape(GL.LINE_STRIP, {{v={RIGHT-14,y+2}}, {v={RIGHT-10,y-2}}, {v={RIGHT-6,y+2}}})
    elseif field.min then
        local p = max(0, min(1, (v-field.min)/(field.max-field.min)))
        local knob = TRACK_LEFT + (TRACK_RIGHT-TRACK_LEFT)*p
        color(0.26, 0.30, 0.32, 1)
        rect(TRACK_LEFT, y-1, TRACK_RIGHT, y+1)
        color(ui.accent)
        rect(TRACK_LEFT, y-1, knob, y+1)
        rect(knob-2, y-5, knob+2, y+5)
        -- Recoil's %g can expand saved fractions into the slider track.
        local value = string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", "") .. field.suffix
        label(value, RIGHT, y, min(13.5, (RIGHT-TRACK_RIGHT-6)/max(1, ui.Width(value, 1))), "rv", ui.accent)
    else
        local x = RIGHT-6
        if v then
            color(ui.accent)
            rect(x-6, y-6, x+6, y+6)
            color(0.06, 0.08, 0.09, 1)
            gl.Shape(GL.TRIANGLE_STRIP, {
                {v={x-4,y}}, {v={x-3,y+1.5}}, {v={x-1,y-3.5}},
                {v={x-1,y-1}}, {v={x+4.5,y+2}}, {v={x+3.5,y+3.5}},
            })
        else
            color(0.41, 0.46, 0.49, 1)
            rect(x-6, y-6, x+6, y+6)
            color(0.07, 0.086, 0.10, 1)
            rect(x-5, y-5, x+5, y+5)
        end
    end
end

local function drawPopup()
    local field = popup.field
    local choices = field.choices
    local low = hitboxes[#hitboxes][2]
    color(0.01, 0.015, 0.02, 0.8)
    rect(TRACK_LEFT-2, low-3, RIGHT+2, popup.top+2)
    color(0.35, 0.39, 0.41, 1)
    rect(TRACK_LEFT-1, low-1, RIGHT+1, popup.top+1)
    for i = popup.start, #hitboxes do
        local b = hitboxes[i]
        local choice = choices[b.data]
        local selected = choice[1] == field.value
        if selected then color(0.26, 0.23, 0.17, 1) else color(0.13, 0.16, 0.18, 1) end
        rect(b[1], b[2], b[3], b[4])
        local title = choice[2]
        if choice.removed then title = title .. " (delete)" end
        label(title, TRACK_LEFT+7, b[2]+CHOICE/2, min(13, (RIGHT-TRACK_LEFT-18)/max(1,ui.Width(title,1))), "v",
            choice.removed and ui.red or (selected and ui.accent or ui.text))
    end
    local visible = #hitboxes - popup.start + 1
    if #choices > visible then
        local unit = (popup.top - low) / #choices
        local y = popup.top - (popup.first-1)*unit
        color(ui.accent)
        rect(RIGHT-3, y-visible*unit, RIGHT, y)
    end
end

local function drawWindow()
    gl.PushMatrix()
    gl.Translate(left, bottom, 0)
    gl.Scale(scale, scale, 1)
    color(0.02, 0.03, 0.04, 0.9)
    rect(-2, -2, WIDTH+2, panelHeight+2)
    color(0.32, 0.36, 0.38, 1)
    rect(-1, -1, WIDTH+1, panelHeight+1)
    color(0.086, 0.102, 0.11, 1)
    rect(0, 0, WIDTH, panelHeight)
    local top = panelHeight - HEADER
    color(0.13, 0.155, 0.17, 1)
    rect(0, top, WIDTH, panelHeight)
    label("Options", MARGIN, top+HEADER/2, 15.5)
    for i, section in ipairs(draft.tabs) do
        local b = hitboxes[i]
        if i == tab then
            color(0.19, 0.21, 0.22, 1)
            rect(b[1], top, b[3], panelHeight)
            color(ui.accent)
            rect(b[1], top, b[3], top+1.5)
        end
        label(section.name, (b[1]+b[3])/2, top+HEADER/2, 12.5, "cv", i == tab and ui.accent or ui.muted)
    end
    local x, y = WIDTH-HEADER/2, top+HEADER/2
    color(ui.muted)
    gl.Shape(GL.LINES, {{v={x-4,y-4}}, {v={x+4,y+4}}, {v={x+4,y-4}}, {v={x-4,y+4}}})
    local pages = draft.tabs[tab].pages
    if #pages > 1 then
        color(0.105, 0.125, 0.14, 1)
        rect(0, top-SUBHEADER, WIDTH, top)
        for i, group in ipairs(pages) do
            local b = hitboxes[#draft.tabs+1+i]
            if i ~= 1 then
                color(0.23, 0.26, 0.27, 1)
                rect(b[1], b[2]+5, b[1]+1, b[4]-5)
            end
            label(group.name, (b[1]+b[3])/2, top-SUBHEADER/2, 12.5, "cv", i == page and ui.accent or ui.muted)
        end
        top = top - SUBHEADER
    end
    for i, field in ipairs(rows) do
        local base = top - PAD - i*ROW
        drawRow(field, base+ROW/2)
        if i ~= #rows then
            color(0.16, 0.185, 0.196, 1)
            rect(MARGIN, base, RIGHT, base+1/scale)
        end
    end
    color(0.12, 0.145, 0.16, 1)
    rect(0, 0, WIDTH, FOOTER)
    color(0.28, 0.31, 0.33, 1)
    rect(0, FOOTER-1, WIDTH, FOOTER)
    rect(RIGHT-134, 5, RIGHT-70, FOOTER-5)
    color(0.14, 0.17, 0.19, 1)
    rect(RIGHT-133, 6, RIGHT-71, FOOTER-6)
    label("Cancel", RIGHT-102, FOOTER/2, 13, "cv")
    color(ui.accent)
    rect(RIGHT-64, 5, RIGHT, FOOTER-5)
    color(0.05, 0.07, 0.08, 1)
    text("Apply", RIGHT-32, FOOTER/2, 13.5, "cv")
    if popup then drawPopup() end
    gl.PopMatrix()
    color(1, 1, 1, 1)
end

function widget:DrawScreen()
    if not draft or Spring.IsGUIHidden() then return end
    if dirty then
        local pad = math.ceil(2 * scale)
        ui.Cache(window, drawWindow, left - pad, bottom - pad,
            math.ceil(WIDTH * scale) + 2 * pad, math.ceil(panelHeight * scale) + 2 * pad)
        dirty = false
    end
    color(0.008, 0.02, 0.035, 0.40)
    rect(0, 0, width, height)
    ui.DrawCached(window)
    -- Only the hover highlight is dynamic. No polling of engine settings.
    local b = hit(localPoint(Spring.GetMouseState()))
    if b then
        color(1, 1, 1, 0.055)
        rect(left+b[1]*scale, bottom+b[2]*scale, left+b[3]*scale, bottom+b[4]*scale)
        color(1, 1, 1, 1)
    end
end

local function changeSlider(x)
    local f = drag
    local t = max(0, min(1, (x-TRACK_LEFT)/(TRACK_RIGHT-TRACK_LEFT)))
    local v = min(f.max, f.min + f.step*floor(0.5 + t*(f.max-f.min)/f.step))
    if v ~= f.value then
        draft.edit(f, v)
        dirty = true
    end
end

local function changePage(step)
    local n = #draft.tabs[tab].pages
    if n > 1 then
        page = (page-1+step) % n + 1
        layout()
    end
end

local function selectTab(i)
    tab, page, popup, drag, pressed = i, 1, nil, nil, nil
    layout()
end

local function activate(b, button)
    local action, data = b.action, b.data
    if action == "cancel" then
        toggle(false)
    elseif action == "apply" then
        apply()
    elseif action == "tab" then
        selectTab(data)
    elseif action == "page" then
        page = data
        layout()
    elseif action == "field" then
        if data.choices then
            popup = {field=data, anchor=(b[2]+b[4])/2, selected=1}
            for i, choice in ipairs(data.choices) do
                if choice[1] == data.value then popup.selected = i end
            end
            layout()
        elseif not data.min then
            draft.edit(data, not data.value)
            dirty = true
        end
    elseif action == "choice" then
        local field = popup.field
        local choice = field.choices[data]
        if button == 3 and choice[4] then
            choice.removed = not choice.removed
            field.value = draft.detectProfile()
        elseif button == 1 and not choice.removed then
            draft.edit(field, choice[1])
            popup = nil
        end
        layout()
    end
end

function widget:IsAbove(x, y)
    if not draft or Spring.IsGUIHidden() then return false end
    return not (WG.topbar and WG.topbar.IsMenuAt and WG.topbar.IsMenuAt(x, y))
end

function widget:MousePress(x, y, button)
    if not self:IsAbove(x, y) then return false end
    x, y = localPoint(x, y)
    local b = hit(x, y)
    if popup and not b then
        popup = nil
        layout()
    elseif x < 0 or y < 0 or x > WIDTH or y > panelHeight then
        toggle(false)
    elseif b and button == 1 and b.action == "field" and b.data.min then
        if x >= TRACK_LEFT - 5 and x <= TRACK_RIGHT + 5 then
            drag = b.data
            changeSlider(x)
        end
    elseif b and (button == 1 or b.action == "choice") then
        pressed = b
    end
    return true
end

function widget:MouseMove(x, y)
    if drag then changeSlider(localPoint(x, y)) end
end

function widget:MouseRelease(x, y, button)
    local b = pressed
    pressed = nil
    if drag then
        changeSlider(localPoint(x, y))
        drag = nil
    elseif draft and b and b == hit(localPoint(x, y)) then
        activate(b, button)
    end
    return -1
end

function widget:MouseWheel(up)
    if not draft or Spring.IsGUIHidden() then return false end
    local step = up and -1 or 1
    if popup then
        popup.first = popup.first + step
        layout()
    else
        changePage(step)
    end
    return true
end

function widget:KeyPress(key, mods, repeatKey)
    if not draft or Spring.IsGUIHidden() then return false end
    if key == 27 then
        if popup then popup = nil layout() else toggle(false) end
    elseif key == 9 then
        selectTab((tab-1+(mods.shift and -1 or 1)) % #draft.tabs + 1)
    elseif key == 13 and not repeatKey and not popup then
        apply()
    else
        return false
    end
    return true
end

function widget:Initialize()
    widgetHandler:RemoveWidgetCallIn("DrawScreen", widget)
    widgetHandler:RemoveWidgetCallIn("IsAbove", widget)
    WG.options = {toggle=toggle, isvisible=function() return draft ~= nil end}
end

function widget:Shutdown()
    ui.Release(window)
    WG.options = nil
end

function widget:TextCommand(command)
    if command == "options" then
        toggle()
        return true
    end
    if command == "savepreset" or command:match("^savepreset%s") then
        local config = draft or collect(widgetHandler, WG, customPresets)
        local name = command:match("^savepreset%s+(%S+)")
        if not name then
            name = "custom"
            local i = 1
            while customPresets[name] do
                i = i+1
                name = "custom" .. i
            end
        end
        if config.save(name) then
            Spring.Echo("Saved graphics preset " .. name)
            if draft then popup = nil layout() end
        else
            Spring.Echo("Graphics preset already exists: " .. name)
        end
        return true
    end
end

function widget:GetConfigData()
    return {customPresets=customPresets}
end

function widget:SetConfigData(data)
    customPresets = data.customPresets or {}
    -- Migrate the old widget-only preference once. The engine is now the
    -- single source of truth across LuaUI reloads and restarts.
    if type(data.minimapIconsize) == "number" and data.minimapIconsize ~= 2.5
        and Spring.GetConfigFloat("MiniMapUnitSize", 2.5) == 2.5 then
        Spring.SetConfigFloat("MiniMapUnitSize", data.minimapIconsize)
        Spring.SendCommands("minimap unitsize " .. data.minimapIconsize)
    end
end
