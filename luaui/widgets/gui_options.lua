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
local closeButton = VFS.Include("LuaUI/Widgets/Include/CloseButton.lua")
local collect = VFS.Include("LuaUI/Widgets/Include/ClassicSettings.lua")
local color, rect, text = gl.Color, gl.Rect, ui.Text
local max, min, floor = math.max, math.min, math.floor
local WIDTH, HEADER, ROW = 492, 29, 23
local TITLE, SUBHEADER, CHOICE = 68, 22, 20
local TOP_OFFSET = 126 -- balance the short Quick page and the longest detail page
local PAD, MARGIN = 5, 12
local TRACK_LEFT, TRACK_RIGHT, RIGHT = 214, 430, WIDTH-MARGIN
local customPresets = {}
local preferredWater
local model, tab, page, popup, pressed, drag, pendingX
local width, height, left, bottom, scale, rows, panelHeight
local hitboxes = {}
local window, dirty = {}, true
local position = ui.WindowDrag()

local function box(x1, y1, x2, y2, action, data)
    local b = {x1, y1, x2, y2, action=action, data=data}
    hitboxes[#hitboxes+1] = b
    return b
end

-- Keep the tab strip in place when changing between short and tall pages.
local function layout()
    dirty = true
    local pages = model.tabs[tab].pages
    rows = pages[page]
    local sub = #pages > 1 and SUBHEADER or 0
    panelHeight = HEADER + sub + #rows * ROW + 2*PAD
    left = floor((width-WIDTH*scale)/2)
    bottom = floor(height/2 + (TOP_OFFSET-panelHeight)*scale)
    position:SetBounds(width, height, left, bottom, left + WIDTH*scale, bottom + panelHeight*scale)
    hitboxes = {}
    local top = panelHeight - HEADER
    local tabWidth = (WIDTH - HEADER - TITLE) / #model.tabs
    for i = 1, #model.tabs do
        box(TITLE + (i-1)*tabWidth, top, TITLE + i*tabWidth, panelHeight, "tab", i)
    end
    box(WIDTH-HEADER, top, WIDTH, panelHeight, "close")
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

local function edit(field, value)
    if field.id == "preset" then
        preferredWater = field.choices[value][3].water or preferredWater
    elseif field.id == "water" then
        preferredWater = value
    end
    local updated, presetChanged = model.edit(field, value)
    if updated then
        model = updated
        tab = min(tab, #model.tabs)
        page = min(page, #model.tabs[tab].pages)
        layout()
    elseif not drag or presetChanged then
        dirty = true
    end
end

local function changeSlider(x)
    pendingX = nil
    local f = drag.data
    local t = max(0, min(1, (x-TRACK_LEFT)/(TRACK_RIGHT-TRACK_LEFT)))
    local v = min(f.max, f.min + f.step*floor(0.5 + t*(f.max-f.min)/f.step))
    if v ~= f.value then edit(f, v) end
end

-- Collapse high-frequency motion into one edit per update. A release
-- always applies its exact final position, even between two frames.
function widget:Update()
    if pendingX then changeSlider(pendingX) end
end

local function finishDrag()
    position:Stop()
    if pendingX then changeSlider(pendingX) end
    drag, pressed = nil, nil
end

function widget:ViewResize()
    if not model then return end
    finishDrag()
    width, height = gl.GetViewSizes()
    -- Keep the track still during a drag and Options readable at minimum scale.
    local base = ui.BaseScale(width, height)
    scale = min(base, max(1, base * 0.86))
    popup = nil
    layout()
end

function widget:FontsChanged()
    dirty = true
end

-- While closed, skip the update, draw and pointer hit-test lists.
local function toggle(state)
    if state == nil then state = not model end
    if state == (model ~= nil) then return end
    finishDrag()
    popup = nil
    if state then
        model = collect(widgetHandler, WG, customPresets)
        tab, page = 1, 1
        widget:ViewResize()
        widgetHandler:UpdateWidgetCallIn("Update", widget)
        widgetHandler:UpdateWidgetCallIn("DrawScreen", widget)
        widgetHandler:UpdateWidgetCallIn("IsAbove", widget)
    else
        model, rows, hitboxes = nil, nil, {}
        widgetHandler:RemoveWidgetCallIn("Update", widget)
        widgetHandler:RemoveWidgetCallIn("DrawScreen", widget)
        widgetHandler:RemoveWidgetCallIn("IsAbove", widget)
        ui.Release(window)
    end
end

local function localPoint(x, y)
    return (x - position.x - left) / scale, (y - position.y - bottom) / scale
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

local function drawSlider(field, y)
    local v = field.value
    local p = max(0, min(1, (v-field.min)/(field.max-field.min)))
    local knob = TRACK_LEFT + (TRACK_RIGHT-TRACK_LEFT)*p
    color(0.25, 0.29, 0.31, 1)
    rect(TRACK_LEFT, y-1, TRACK_RIGHT, y+1)
    if field.id == "scale" then
        local normal = TRACK_LEFT + (100-field.min)/(field.max-field.min)*(TRACK_RIGHT-TRACK_LEFT)
        color(ui.muted)
        rect(normal-0.5, y-4, normal+0.5, y+4)
    end
    color(0.69, 0.57, 0.36, 1)
    rect(TRACK_LEFT, y-1, knob, y+1)
    color(ui.accent)
    rect(knob-2, y-5, knob+2, y+5)
    -- Recoil's %g can expand saved fractions into the slider track.
    local value = string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", "") .. field.suffix
    label(value, RIGHT, y, min(13.5, (RIGHT-TRACK_RIGHT-6)/max(1, ui.Width(value, 1))), "rv", ui.accent)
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
        if not drag or field ~= drag.data then drawSlider(field, y) end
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
        local confirm = popup.confirm == b.data
        local title = confirm and ("Right-click again to delete " .. choice[2]) or choice[2]
        label(title, TRACK_LEFT+7, b[2]+CHOICE/2, min(13, (RIGHT-TRACK_LEFT-18)/max(1,ui.Width(title,1))), "v",
            confirm and ui.red or (selected and ui.accent or ui.text))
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
    color(0.25, 0.29, 0.31, 1)
    local line = 1/scale
    rect(-line, -line, WIDTH+line, panelHeight+line)
    color(0.086, 0.102, 0.11, 1)
    rect(0, 0, WIDTH, panelHeight)
    local top = panelHeight - HEADER
    color(0.115, 0.14, 0.155, 1)
    rect(0, top, WIDTH, panelHeight)
    label("Options", MARGIN, top+HEADER/2, 15.5)
    for i, section in ipairs(model.tabs) do
        local b = hitboxes[i]
        if i == tab then
            color(0.195, 0.20, 0.195, 1)
            rect(b[1], top, b[3], panelHeight)
            color(ui.accent)
            rect(b[1], top, b[3], top+1.5)
        end
        label(section.name, (b[1]+b[3])/2, top+HEADER/2, 12.5, "cv", i == tab and ui.accent or ui.muted)
    end
    local x, y = WIDTH-HEADER/2, top+HEADER/2
    color(0.24, 0.28, 0.30, 1)
    rect(WIDTH-HEADER, top+6, WIDTH-HEADER+line, panelHeight-6)
    color(ui.text)
    gl.Shape(GL.LINES, {{v={x-4,y-4}}, {v={x+4,y+4}}, {v={x+4,y-4}}, {v={x-4,y+4}}})
    local pages = model.tabs[tab].pages
    if #pages > 1 then
        color(0.105, 0.125, 0.14, 1)
        rect(0, top-SUBHEADER, WIDTH, top)
        for i, group in ipairs(pages) do
            local b = hitboxes[#model.tabs+1+i]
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
            color(0.145, 0.165, 0.18, 1)
            rect(MARGIN, base, RIGHT, base+line)
        end
    end
    if popup then drawPopup() end
    gl.PopMatrix()
    color(1, 1, 1, 1)
end

function widget:DrawScreen()
    if not model or Spring.IsGUIHidden() then return end
    if dirty then
        local pad = math.ceil(2 * scale)
        ui.Cache(window, drawWindow, left - pad, bottom - pad,
            math.ceil(WIDTH * scale) + 2 * pad, math.ceil(panelHeight * scale) + 2 * pad)
        dirty = false
    end
    local moved = position.x ~= 0 or position.y ~= 0
    if moved then
        gl.PushMatrix()
        gl.Translate(position.x, position.y, 0)
    end
    ui.DrawCached(window)
    -- Keep the rest of the window cached while a single slider moves.
    if drag then
        gl.PushMatrix()
        gl.Translate(left, bottom, 0)
        gl.Scale(scale, scale, 1)
        drawSlider(drag.data, (drag[2]+drag[4])/2)
        gl.PopMatrix()
        color(1, 1, 1, 1)
    end
    local b = drag or hit(localPoint(Spring.GetMouseState()))
    if b and b.action == "close" then
        closeButton.Draw(left+b[3]*scale, bottom+b[4]*scale, HEADER*scale)
    elseif b then
        color(1, 1, 1, 0.055)
        rect(left+b[1]*scale, bottom+b[2]*scale, left+b[3]*scale, bottom+b[4]*scale)
        color(1, 1, 1, 1)
    end
    if moved then gl.PopMatrix() end
end

local function changePage(step)
    local n = #model.tabs[tab].pages
    if n > 1 then
        page = (page-1+step) % n + 1
        layout()
    end
end

local function selectTab(i)
    finishDrag()
    tab, page, popup = i, 1, nil
    layout()
end

local function activate(b, button)
    local action, data = b.action, b.data
    if action == "close" then
        toggle(false)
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
            edit(data, not data.value)
        end
    elseif action == "choice" then
        local field = popup.field
        local choice = field.choices[data]
        if button == 3 and choice[4] then
            if popup.confirm == data then
                model.deletePreset(data)
                popup = nil
            else
                popup.confirm = data
            end
        elseif button == 1 then
            popup = nil
            edit(field, choice[1])
        end
        layout()
    end
end

function widget:IsAbove(x, y)
    if not model or Spring.IsGUIHidden() then return false end
    return not (WG.topbar and WG.topbar.IsMenuAt and WG.topbar.IsMenuAt(x, y))
end

function widget:MousePress(x, y, button)
    if not self:IsAbove(x, y) then return false end
    if button == 2 then
        if not drag and not pressed then position:Start(x, y) end
        return true
    end
    if position.grabX then return true end
    x, y = localPoint(x, y)
    local b = hit(x, y)
    if popup and not b then
        popup = nil
        layout()
    elseif b and button == 1 and b.action == "field" and b.data.min then
        if x >= TRACK_LEFT - 5 and x <= TRACK_RIGHT + 5 then
            drag, dirty = b, true
            changeSlider(x)
        end
    elseif b and (button == 1 or b.action == "choice") then
        pressed = b
    end
    return true
end

function widget:MouseMove(x, y)
    if drag then pendingX = localPoint(x, y) else position:Move(x, y) end
end

function widget:MouseRelease(x, y, button)
    if button == 2 then
        position:Stop()
        return -1
    end
    local b = pressed
    pressed = nil
    if drag then
        changeSlider(localPoint(x, y))
        drag, dirty = nil, true
    elseif model and b and b == hit(localPoint(x, y)) then
        activate(b, button)
    end
    return -1
end

function widget:MouseWheel(up)
    if not model or Spring.IsGUIHidden() then return false end
    if drag or position.grabX then return true end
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
    if not model or Spring.IsGUIHidden() then return false end
    if key == 27 then
        if popup then popup = nil layout() else toggle(false) end
    elseif key == 9 then
        selectTab((tab-1+(mods.shift and -1 or 1)) % #model.tabs + 1)
    elseif key == 13 and not repeatKey and not popup then
        toggle(false)
    else
        return false
    end
    return true
end

function widget:Initialize()
    -- Apply Techa's camera limits without overwriting other games' preferences.
    if Spring.GetConfigInt("EdgeMoveDynamic", 1) == 0 then
        Spring.SetConfigInt("EdgeMoveDynamic", 1, true)
    end
    if Spring.GetConfigFloat("EdgeMoveWidth", 0.02) > 0.02 then
        Spring.SetConfigFloat("EdgeMoveWidth", 0.02, true)
    end
    widgetHandler:RemoveWidgetCallIn("Update", widget)
    widgetHandler:RemoveWidgetCallIn("DrawScreen", widget)
    widgetHandler:RemoveWidgetCallIn("IsAbove", widget)
    WG.options = {toggle=toggle, isvisible=function() return model ~= nil end}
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
        local config = model or collect(widgetHandler, WG, customPresets)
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
            if model then popup = nil layout() end
        else
            Spring.Echo("Graphics preset already exists: " .. name)
        end
        return true
    end
end

function widget:GetConfigData()
    return {customPresets=customPresets, preferredWater=preferredWater}
end

function widget:SetConfigData(data)
    customPresets = data.customPresets or {}
    -- Some map gadgets switch Recoil to Basic water at startup. Restore
    -- only a mode explicitly chosen in Options, after those gadgets ran.
    local water = data.preferredWater
    if type(water) == "number" and water >= 0 and water <= 4 and water == floor(water) then
        preferredWater = water
        if Spring.GetConfigInt("Water", 1) ~= water then
            Spring.SendCommands("water " .. water)
        end
    end
    -- Migrate the old widget-only preference once. The engine is now the
    -- single source of truth across LuaUI reloads and restarts.
    if type(data.minimapIconsize) == "number" and data.minimapIconsize ~= 2.5
        and Spring.GetConfigFloat("MiniMapUnitSize", 2.5) == 2.5 then
        Spring.SetConfigFloat("MiniMapUnitSize", data.minimapIconsize)
        Spring.SendCommands("minimap unitsize " .. data.minimapIconsize)
    end
end
