function widget:GetInfo()
    return {
        name = "Pause Screen",
        desc = "Animated Classic pause indicator",
        author = "very_bad_soldier, TechA contributors",
        license = "GNU GPL v2",
        layer = 0,
        enabled = true,
    }
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local close = VFS.Include("LuaUI/Widgets/Include/CloseButton.lua")
local color, rect, vertex = gl.Color, gl.Rect, gl.Vertex
local min, max, floor = math.min, math.max, math.floor
local WIDTH, HEIGHT, CLOSE = 304, 78, 20
local ENTER, EXIT, DIM = 0.30, 0.16, 0.20
local cache, dial = {}, {}
local font
local scale, left, bottom, width, height, key
local paused, dimmed, dimMatch = false, false, false
local phase, opacity, lastTime = 0, 1
local offset = 0

-- Paint the stationary artwork once at screen resolution.
local function plate()
    color(0.048, 0.062, 0.073, 0.97)
    vertex(0, 0)
    vertex(WIDTH, 0)
    color(0.108, 0.131, 0.148, 0.95)
    vertex(WIDTH, HEIGHT)
    vertex(0, HEIGHT)
    color(0.95, 0.59, 0.16, 0.10)
    vertex(0, 0)
    color(0.95, 0.59, 0.16, 0)
    vertex(91, 0)
    vertex(91, HEIGHT)
    color(0.95, 0.59, 0.16, 0.10)
    vertex(0, HEIGHT)
end

local function halo()
    color(1, 0.65, 0.18, 0.23)
    vertex(39, 39)
    color(1, 0.59, 0.12, 0)
    for i = 0, 48 do
        local a = i * math.pi / 24
        vertex(39 + 39 * math.cos(a), 39 + 39 * math.sin(a))
    end
end

local function dialGeometry()
    color(1, 0.85, 0.57, 0.62)
    for i = 0, 47 do
        local angle = i * math.pi / 24
        local x, y = math.cos(angle), math.sin(angle)
        local r, w = i%6 == 0 and 26 or 28, i%6 == 0 and 0.65 or 0.32
        vertex(x*r - y*w, y*r + x*w)
        vertex(x*30 - y*w, y*30 + x*w)
        vertex(x*30 + y*w, y*30 - x*w)
        vertex(x*r + y*w, y*r - x*w)
    end

    color(1, 0.73, 0.32, 1)
    for q = 0, 3 do
        for i = 0, 29 do
            local a = math.rad(q * 90 + 5 + i * 80/30)
            local b = math.rad(q * 90 + 5 + (i+1) * 80/30)
            vertex(22 * math.cos(a), 22 * math.sin(a))
            vertex(24 * math.cos(a), 24 * math.sin(a))
            vertex(24 * math.cos(b), 24 * math.sin(b))
            vertex(22 * math.cos(b), 22 * math.sin(b))
        end
    end
end

-- Supersample only the small rotating dial, independent of game MSAA.
local function paintDial()
    gl.PushMatrix()
    gl.Scale(2*scale, 2*scale, 1)
    gl.BeginEnd(GL.QUADS, dialGeometry)
    gl.PopMatrix()
end

local function paint()
    gl.PushMatrix()
    gl.Scale(scale, scale, 1)
    gl.BeginEnd(GL.QUADS, plate)
    gl.BeginEnd(GL.TRIANGLE_FAN, halo)
    color(0.83, 0.88, 0.92, 0.23)
    rect(0, HEIGHT-0.7, WIDTH, HEIGHT)
    rect(78, 12, 78.6, HEIGHT-12)
    rect(204, 60, 267, 60.6)
    color(ui.accent)
    rect(0, HEIGHT-1.6, 78, HEIGHT)
    gl.PushMatrix()
    gl.Translate(WIDTH-CLOSE/2, HEIGHT-CLOSE/2, 0)
    gl.Rotate(45, 0, 0, 1)
    rect(-4.5, -0.5, 4.5, 0.5)
    rect(-0.5, -4.5, 0.5, 4.5)
    gl.PopMatrix()

    font:Begin()
    font:SetOutlineColor(0, 0, 0, 1)
    font:SetTextColor(ui.accent)
    font:Print("TECH ANNIHILATION", 92, 60, 8, "vo")
    font:SetTextColor(ui.text)
    font:Print("GAME PAUSED", 91, 41, 18.5, "vo")
    font:End()

    local size = 12
    local keyWidth = min(74, ui.Width(key, size) + 10)
    local x = 92 + ui.Width("Press", size) + 5
    color(0.93, 0.81, 0.56, 0.42)
    rect(x, 11, x+keyWidth, 25)
    color(0.16, 0.17, 0.17, 1)
    rect(x+0.6, 12.3, x+keyWidth-0.6, 24.4)
    ui.BeginText()
    ui.Text("Press", 92, 18, size, "v", ui.muted)
    ui.Text("to resume", x+keyWidth+5, 18, size, "v", ui.muted)
    ui.Text(key, x+keyWidth/2, 18, min(size, (keyWidth-8) / ui.Width(key, 1)), "cv", ui.accent)
    ui.EndText()
    gl.PopMatrix()
    color(1, 1, 1, 1)
end

function widget:ViewResize()
    local w, h = widgetHandler:GetViewSizes()
    scale = ui.Scale(w, h)
    width, height = math.ceil(WIDTH*scale), math.ceil(HEIGHT*scale)
    left, bottom = floor((w-width)/2), floor((h-height)/2)
    ui.Release(cache)
    ui.Release(dial)
end

function widget:GamePaused(_, value)
    if value == paused then return end
    paused = value
    if paused then
        dimmed = dimMatch
        local keys = Spring.GetActionHotKeys("pause")
        local binding = (keys and keys[1] or "Pause"):gsub("^[Aa]ny%+", ""):upper()
        if binding ~= key then
            key = binding
            ui.Release(cache)
        end
        if phase == 0 then opacity = dimmed and DIM or 1 end
        widgetHandler:UpdateCallIn("DrawScreen")
    end
    lastTime = Spring.GetTimer()
end

function widget:Initialize()
    self:ViewResize()
    widgetHandler:RemoveCallIn("DrawScreen")
    local _, _, current = Spring.GetGameSpeed()
    self:GamePaused(nil, current)
end

function widget:Shutdown()
    ui.Release(cache)
    ui.Release(dial)
    if font then gl.DeleteFont(font) end
end

function widget:DrawScreen()
    local now = Spring.GetTimer()
    local dt = Spring.DiffTimers(now, lastTime)
    lastTime = now
    phase = min(1, max(0, phase + dt / (paused and ENTER or -EXIT)))
    if phase == 0 and not paused then
        widgetHandler:RemoveCallIn("DrawScreen")
        return
    end
    if dimmed then
        opacity = max(DIM, opacity - dt * 4)
    else
        opacity = min(1, opacity + dt * 4)
    end
    local ease = 1 - (1-phase)^3
    offset = floor(10 * scale * (ease-1) + 0.5)
    if Spring.IsGUIHidden() then return end

    if not cache.list and not cache.ready then
        font = font or gl.LoadFont("LuaUI/Fonts/microgrammadbold.ttf", 48, 4, 25)
        ui.Cache(cache, paint, 0, 0, width, height)
    end
    if not dial.list and not dial.ready then
        local r = math.ceil(31*scale)*2
        ui.Cache(dial, paintDial, -r, -r, 2*r, 2*r)
    end
    local alpha = opacity * phase * (2-phase)
    gl.PushMatrix()
    gl.Translate(left, bottom+offset, 0)
    ui.DrawCached(cache, alpha)
    local center = floor(39*scale + 0.5)
    gl.Translate(center, center, 0)
    gl.PushMatrix()
    gl.Rotate(65*(1-ease), 0, 0, 1)
    gl.Scale(0.5, 0.5, 1)
    ui.DrawCached(dial, alpha)
    gl.PopMatrix()
    gl.Scale(scale, scale, 1)
    local gap = 2.5 + 6*(1-ease)
    color(1, 0.84, 0.54, alpha)
    rect(-gap-6, -10*ease, -gap, 10*ease)
    rect(gap, -10*ease, gap+6, 10*ease)
    gl.PopMatrix()
    color(1, 1, 1, 1)
    if paused and not dimmed then
        local x, y = Spring.GetMouseState()
        close.DrawHover(left+width, bottom+height+offset, CLOSE*scale, x, y)
    end
end

function widget:IsAbove(x, y)
    return paused and not dimmed and x >= left and x <= left+width
        and y >= bottom+offset and y <= bottom+offset+height
end

function widget:MousePress(x, y, button)
    if not self:IsAbove(x, y) then return false end
    dimmed = true
    dimMatch = button == 3
    return true
end

function widget:GetTooltip(x, y)
    if self:IsAbove(x, y) then
        return "Left click to dim this pause.\nRight click to dim all pauses this match."
    end
end
