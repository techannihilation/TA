function widget:GetInfo()
    return {
        name = "Volume OSD",
        desc = "Classic master volume indicator and shortcuts",
        author = "Jools, TechA contributors",
        license = "GNU GPL, v2 or later",
        layer = 0,
        enabled = true,
    }
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local testSound = LUAUI_DIRNAME .. "sounds/volume_osd/pop.wav"
local plus, minus = Spring.GetKeyCode("+"), Spring.GetKeyCode("-")
local padPlus, padMinus = Spring.GetKeyCode("numpad+"), Spring.GetKeyCode("numpad-")
local equals = Spring.GetKeyCode("=")
local color, rect, vertex = gl.Color, gl.Rect, gl.Vertex
local volume, label, shownAt
local x, y, scale, opacity
local width, height = 220, 30

function widget:ViewResize()
    local w, h = gl.GetViewSizes()
    scale = ui.Scale(w, h)
    x, y = math.floor((w - width * scale) / 2), math.floor(h / 6)
    opacity = Spring.GetConfigFloat("TechaHUDOpacity", 0.82)
end

function widget:Initialize()
    self:ViewResize()
    widgetHandler:RemoveCallIn("DrawScreen")
end

function widget:KeyPress(key, mods, isRepeat)
    if mods.alt then return false end
    local up = key == plus or key == padPlus or (key == equals and mods.shift)
    if not up and key ~= minus and key ~= padMinus then return false end
    if mods.shift and key ~= equals and key ~= plus then return false end

    local current = Spring.GetConfigInt("snd_volmaster", 60)
    -- Keep the shortcut ceiling at 100%, without clipping a boost set in Options.
    volume = up and math.min(current + 2, math.max(100, current)) or math.max(0, current - 2)
    Spring.SetConfigInt("snd_volmaster", volume)
    if not isRepeat then Spring.PlaySoundFile(testSound, 1.0) end
    label = volume .. "%"
    if not shownAt then widgetHandler:UpdateCallIn("DrawScreen") end
    shownAt = Spring.GetTimer()
    return true
end

local function speaker()
    vertex(11, 12)
    vertex(15, 12)
    vertex(15, 18)
    vertex(11, 18)
    vertex(15, 12)
    vertex(20, 8)
    vertex(20, 22)
    vertex(15, 18)
end

function widget:DrawScreen()
    local age = Spring.DiffTimers(Spring.GetTimer(), shownAt)
    if age >= 3 then
        shownAt = nil
        widgetHandler:RemoveCallIn("DrawScreen")
        return
    end
    local alpha = math.min(1, (3 - age) * 2)
    local tint = volume == 0 and ui.red or ui.accent
    gl.PushMatrix()
    gl.Translate(x, y, 0)
    gl.Scale(scale, scale, 1)
    color(0.055, 0.071, 0.082, opacity * alpha)
    rect(0, 0, width, height)
    color(0.78, 0.83, 0.85, 0.18 * alpha)
    rect(0, height - 1, width, height)
    color(0.018, 0.028, 0.035, 0.86 * alpha)
    rect(72, 12, 176, 18)
    color(tint[1], tint[2], tint[3], alpha)
    gl.BeginEnd(GL.QUADS, speaker)
    if volume > 0 then
        rect(22, 13, 23.5, 17)
        if volume >= 50 then rect(25, 11, 26.5, 19) end
        rect(72, 13, 72 + math.min(volume, 100) * 1.04, 17)
    end
    ui.Text(label, width - 10, 15, 12.5, "rv", tint[1], tint[2], tint[3], alpha)
    ui.Text("Volume", 33, 15, 11.5, "v", 1, 1, 1, alpha)
    gl.PopMatrix()
    color(1, 1, 1, 1)
end
