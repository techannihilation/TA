-- Shared Classic HUD metrics. Coordinates passed to the drawing helpers are
-- bottom-left and top-right, in the caller's coordinate system.
local ui = {
    iconFrame = 0.30, -- fraction of the original portrait border
    text   = {0.98, 0.98, 0.98, 1},
    muted  = {0.77, 0.80, 0.82, 1},
    accent = {0.96, 0.83, 0.60, 1},
    green  = {0.59, 0.95, 0.52, 1},
    red    = {1.00, 0.52, 0.45, 1},
}

local color, rect, vertex = gl.Color, gl.Rect, gl.Vertex
local text, width = gl.Text, gl.GetTextWidth
local fontScale = 0.8

function ui.Scale(vsx, vsy)
    local scale = math.max(0.9, math.min(1.05, Spring.GetConfigFloat("TechaHUDScale", 1)))
    return math.min(vsx / 1024, vsy / 576) * scale
end

-- Keep layout, clipping and mouse targets independent of the smaller type.
function ui.Text(label, x, y, size, options)
    text(label, x, y, size * fontScale, options or "")
end

function ui.Width(label, size)
    return width(label) * size * fontScale
end

local function gradient(x1, y1, x2, y2, bottom, top)
    color(bottom)
    vertex(x1, y1)
    vertex(x2, y1)
    color(top)
    vertex(x2, y2)
    vertex(x1, y2)
end

local function frame(x1, y1, x2, y2)
    rect(x1, y1, x2, y1 + 1)
    rect(x1, y2 - 1, x2, y2)
    rect(x1, y1 + 1, x1 + 1, y2 - 1)
    rect(x2 - 1, y1 + 1, x2, y2 - 1)
end

-- Record static chrome in the owning widget's display list. A settings
-- change sends ViewResize so opacity and geometry are refreshed together.
function ui.Panel(x1, y1, x2, y2)
    local alpha = Spring.GetConfigFloat("TechaHUDOpacity", 0.82)
    color(0.055, 0.071, 0.082, alpha)
    rect(x1 + 1, y1 + 1, x2 - 1, y2 - 1)
    color(0.018, 0.028, 0.035, 0.94)
    frame(x1, y1, x2, y2)
    color(0.78, 0.83, 0.85, 0.16)
    rect(x1 + 1, y2 - 2, x2 - 1, y2 - 1)
    color(1, 1, 1, 1)
end

local normalBottom = {0.12, 0.14, 0.16, 0.83}
local normalTop = {0.25, 0.27, 0.29, 0.89}
local focusBottom = {0.26, 0.23, 0.18, 0.96}
local focusTop = {0.36, 0.32, 0.24, 0.96}

function ui.Button(x1, y1, x2, y2, active, hovered)
    local hot = active or hovered
    gl.BeginEnd(GL.QUADS, gradient, x1, y1, x2, y2,
        hot and focusBottom or normalBottom, hot and focusTop or normalTop)
    if hot then
        color(ui.accent)
        frame(x1, y1, x2, y2)
        if active then
            local pad = (x2 - x1) * 0.25
            rect(x1 + pad, y1, x2 - pad, y1 + 2)
        end
    else
        color(1, 1, 1, 0.13)
        rect(x1, y2 - 1, x2, y2)
    end
    color(1, 1, 1, 1)
end

function ui.Dialog(x1, y1, x2, y2, title)
    color(0.086, 0.102, 0.11, 1)
    rect(x1, y1, x2, y2)
    gl.BeginEnd(GL.QUADS, gradient, x1, y2 - 42, x2, y2, normalBottom, normalTop)
    color(0.34, 0.37, 0.39, 1)
    frame(x1, y1, x2, y2)
    rect(x1, y2 - 43, x2, y2 - 42)
    rect(x2 - 42, y2 - 42, x2 - 41, y2)
    color(ui.text)
    ui.Text(title, x1 + 16, y2 - 21, 17, "v")
    color(ui.accent)
    gl.PushMatrix()
    gl.Translate(x2 - 21, y2 - 21, 0)
    gl.Rotate(45, 0, 0, 1)
    rect(-8, -0.65, 8, 0.65)
    rect(-0.65, -8, 0.65, 8)
    gl.PopMatrix()
    color(1, 1, 1, 1)
end

-- Bake a static panel at screen resolution, leaving hover and active state
-- live. The texture stores premultiplied alpha, so translucent panels can
-- still sit over moving terrain. Fall back to a display list without an FBO.
local function paint(cache, draw)
    gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 0)
    gl.BlendFuncSeparate(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA, GL.ONE, GL.ONE_MINUS_SRC_ALPHA)
    gl.Translate(-1, -1, 0)
    gl.Scale(2 / cache.w, 2 / cache.h, 1)
    gl.Translate(-cache.x, -cache.y, 0)
    draw()
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
    cache.ready = true
end

function ui.Release(cache)
    if cache.texture then gl.DeleteTexture(cache.texture) end
    if cache.list then gl.DeleteList(cache.list) end
    cache.list, cache.texture, cache.ready = nil, nil, nil
end

function ui.Cache(cache, draw, x, y, w, h)
    if cache.list or cache.w ~= w or cache.h ~= h then ui.Release(cache) end
    cache.x, cache.y, cache.w, cache.h = x, y, w, h
    if gl.RenderToTexture and gl.BlendFuncSeparate and gl.CreateTexture and not cache.unsupported then
        cache.texture = cache.texture or gl.CreateTexture(w, h, {
            fbo = true, min_filter = GL.LINEAR, mag_filter = GL.LINEAR,
            wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE,
        })
        if cache.texture then
            cache.ready = false
            gl.RenderToTexture(cache.texture, paint, cache, draw)
            if cache.ready then return end
            ui.Release(cache)
        end
        cache.unsupported = true
    end
    cache.list = gl.CreateList(draw)
end

function ui.DrawCached(cache)
    if cache.list then return gl.CallList(cache.list) end
    color(1, 1, 1, 1)
    gl.Blending(GL.ONE, GL.ONE_MINUS_SRC_ALPHA)
    gl.Texture(cache.texture)
    gl.TexRect(cache.x, cache.y, cache.x + cache.w, cache.y + cache.h, 0, 0, 1, 1)
    gl.Texture(false)
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
end

-- No directory walk on startup, even when the legacy artwork is enabled.
function ui.Icon(id)
    if WG.OtaIcons then
        local cache = WG.classicPortraits
        if not cache then
            cache = {}
            WG.classicPortraits = cache
        end
        if not cache[id] then
            local def = UnitDefs[id]
            if not def then return "#" .. id end
            local file = "LuaUI/Images/oldunitpics/" .. def.name .. ".png"
            if VFS.FileExists(file) then
                cache[id] = file
                -- Most OTA portraits include a translucent frame in the PNG.
                -- Resolve its inset once, only for artwork actually used.
                local info = gl.TextureInfo(file)
                local size = info and info.xsize
                local edge = size == 102 and 3 or (size == 108 or size == 140) and 6
                if edge and info.ysize == size then
                    WG.classicPortraitInsets = WG.classicPortraitInsets or {}
                    WG.classicPortraitInsets[file] = (1 - ui.iconFrame) * edge / size
                end
            else
                cache[id] = "#" .. id
            end
        end
        return cache[id]
    end
    return "#" .. id
end

-- Keep the full UV range for Techa portraits and unframed artwork.
function ui.IconRect(texture, x1, y1, x2, y2)
    if not texture or not gl.Texture(texture) then return end
    local inset = WG.classicPortraitInsets and WG.classicPortraitInsets[texture]
    if inset then
        gl.TexRect(x1, y1, x2, y2, inset, 1 - inset, 1 - inset, inset)
    else
        gl.TexRect(x1, y1, x2, y2)
    end
    gl.Texture(false)
end

return ui
