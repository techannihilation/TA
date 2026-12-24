-- Shared Classic HUD metrics. Coordinates passed to the drawing helpers are
-- bottom-left and top-right, in the caller's coordinate system.
local ui = {
    iconFrame = 0.30, -- fraction of the original portrait border
    rosterTextSize = 13,
    rosterMargin = 7,
    text   = {0.98, 0.98, 0.98, 1},
    muted  = {0.77, 0.80, 0.82, 1},
    accent = {0.96, 0.83, 0.60, 1},
    green  = {0.59, 0.95, 0.52, 1},
    red    = {1.00, 0.52, 0.45, 1},
}

local color, rect, vertex = gl.Color, gl.Rect, gl.Vertex
local fontScale = 0.8

-- Recoil shares the atlas for identical font requests. Keep HUD outlines
-- independent of the engine font and of inline team/chat colour codes.
local font = gl.LoadFont and gl.LoadFont("LuaUI/Fonts/FreeSansBold.otf", 27, 3, 8)
if font then font:SetAutoOutlineColor(false) end

-- Only Classic consumers need a layout pass when the HUD changes. In
-- particular, leave full-screen rendering targets alone on slider drags.
if widget then widget.classicHUD = true end

function ui.ScaleFactor()
    return math.max(0.50, math.min(1.10, Spring.GetConfigFloat("TechaHUDScale", 1)))
end

function ui.BaseScale(vsx, vsy)
    return math.min(vsx / 1024, vsy / 576)
end

function ui.Scale(vsx, vsy)
    return ui.BaseScale(vsx, vsy) * ui.ScaleFactor()
end

-- Keep cached geometry in its original coordinates. Each window owns its
-- screen-space offset, independent of the current UI scale.
local WindowDrag = {}
WindowDrag.__index = WindowDrag

function ui.WindowDrag()
    return setmetatable({x = 0, y = 0}, WindowDrag)
end

function WindowDrag:SetBounds(w, h, left, bottom, right, top)
    self.left, self.bottom, self.right, self.top = left, bottom, right, top
    local reserved = WG.topbar and 31 * ui.Scale(w, h) or 0
    self.maxX = w - right
    self.maxY = math.max(0, h - top - reserved)
    self.x = math.min(self.maxX, math.max(-left, self.x))
    self.y = math.min(self.maxY, math.max(-bottom, self.y))
end

function WindowDrag:Contains(x, y)
    x, y = x - self.x, y - self.y
    return x >= self.left and x <= self.right and y >= self.bottom and y <= self.top
end

function WindowDrag:Start(x, y)
    if self:Contains(x, y) then
        self.grabX, self.grabY = x - self.x, y - self.y
    end
end

function WindowDrag:Move(x, y)
    if not self.grabX then return end
    self.x = math.min(self.maxX, math.max(-self.left, x - self.grabX))
    self.y = math.min(self.maxY, math.max(-self.bottom, y - self.grabY))
end

function WindowDrag:Stop()
    self.grabX, self.grabY = nil, nil
end

-- Keep reference windows compact while preserving readable text on smaller screens.
function ui.ReferenceScale(vsx, vsy)
    local base = ui.BaseScale(vsx, vsy)
    return math.min(base * 0.84, math.max(1, base * 0.70)) * ui.ScaleFactor() * 0.75
end

function ui.BeginText()
    -- Keep the separate alpha blend used by the panel cache.
    if font then font:Begin(true) else gl.BeginText() end
end

function ui.EndText()
    if font then font:End() else gl.EndText() end
end

-- LuaFont uses its own colour, independent of gl.Color. Accept a palette
-- entry or RGBA components so dynamic labels need no temporary tables.
local function printLabel(label, x, y, size, flags, tint, g, b, a)
    if font then
        font:SetTextColor(tint, g, b, a)
        font:SetOutlineColor(0, 0, 0, a or 1)
        font:Print(label, x, y, size, flags)
    else
        if g then color(tint, g, b, a or 1) else color(tint or ui.text) end
        gl.Text(label, x, y, size, flags)
    end
end

function ui.Print(label, x, y, size, options, ...)
    printLabel(label, x, y, size, (options or "") .. "o", ...)
end

-- Dark lettering on a solid light background needs no black outline.
function ui.PlainText(label, x, y, size, options, ...)
    printLabel(label, x, y, size * fontScale, options or "", ...)
end

-- Keep layout, clipping and mouse targets independent of the smaller type.
function ui.Text(label, x, y, size, options, ...)
    ui.Print(label, x, y, size * fontScale, options, ...)
end

function ui.TextWidth(label)
    if font then return font:GetTextWidth(label) end
    return gl.GetTextWidth(label)
end

function ui.Width(label, size)
    return ui.TextWidth(label) * size * fontScale
end

-- Center capitals and digits on one baseline, independent of descenders.
function ui.TextBaseline(center, size)
    return center - size * fontScale * 0.35
end

local function gradient(x1, y1, x2, y2, bottom, top)
    color(bottom)
    vertex(x1, y1)
    vertex(x2, y1)
    color(top)
    vertex(x2, y2)
    vertex(x1, y2)
end

local function frame(x1, y1, x2, y2, openEdge)
    if openEdge ~= "bottom" then rect(x1, y1, x2, y1 + 1) end
    if openEdge ~= "top" then rect(x1, y2 - 1, x2, y2) end
    local low = openEdge == "bottom" and y1 or y1 + 1
    local high = openEdge == "top" and y2 or y2 - 1
    rect(x1, low, x1 + 1, high)
    rect(x2 - 1, low, x2, high)
end

-- Record static chrome in the owning widget's display list. A settings
-- change sends ViewResize so opacity and geometry are refreshed together.
function ui.Panel(x1, y1, x2, y2, openEdge)
    local alpha = Spring.GetConfigFloat("TechaHUDOpacity", 0.82)
    color(0.055, 0.071, 0.082, alpha)
    rect(x1 + 1, openEdge == "bottom" and y1 or y1 + 1, x2 - 1, openEdge == "top" and y2 or y2 - 1)
    color(0.018, 0.028, 0.035, 0.94)
    frame(x1, y1, x2, y2, openEdge)
    if openEdge ~= "top" then
        color(0.78, 0.83, 0.85, 0.16)
        rect(x1 + 1, y2 - 2, x2 - 1, y2 - 1)
    end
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
    ui.Text(title, x1 + 16, y2 - 21, 17, "v", ui.text)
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

local function blit(cache, opacity)
    local a = opacity or 1
    color(a, a, a, a)
    gl.Blending(GL.ONE, GL.ONE_MINUS_SRC_ALPHA)
    gl.Texture(cache.texture)
    gl.TexRect(cache.x, cache.y, cache.x + cache.w, cache.y + cache.h, 0, 0, 1, 1)
    gl.Texture(false)
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
end

function ui.Cache(cache, draw, x, y, w, h)
    if not cache.texture or cache.w ~= w or cache.h ~= h then
        ui.Release(cache)
    elseif cache.list and (x ~= cache.x or y ~= cache.y) then
        gl.DeleteList(cache.list)
        cache.list = nil
    end
    cache.x, cache.y, cache.w, cache.h = x, y, w, h
    if gl.RenderToTexture and gl.BlendFuncSeparate and gl.CreateTexture and not cache.unsupported then
        cache.texture = cache.texture or gl.CreateTexture(w, h, {
            fbo = true, min_filter = GL.LINEAR, mag_filter = GL.LINEAR,
            wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE,
        })
        if cache.texture then
            cache.ready = false
            gl.RenderToTexture(cache.texture, paint, cache, draw)
            if cache.ready then
                -- Repainting changes the pixels, not the texture binding or quad.
                if not cache.list then
                    cache.list = gl.CreateList(blit, cache)
                    if cache.list == 0 then cache.list = nil end
                end
                return
            end
            ui.Release(cache)
        end
        cache.unsupported = true
    end
    cache.list = gl.CreateList(draw)
    if cache.list == 0 then cache.list = nil end
end

function ui.DrawCached(cache, opacity)
    if opacity and opacity < 1 and cache.ready then
        blit(cache, opacity)
        color(1, 1, 1, 1)
    elseif cache.list then
        gl.CallList(cache.list)
    elseif cache.ready then
        blit(cache)
    end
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

-- Both the selection and its cargo use the same portrait grid. The
-- caller caches the panel and keeps hover feedback outside the texture.
function ui.UnitGridBounds(vsx, vsy, scale, count, cargo)
    local available = math.max(1, vsx - 576 * scale - 8)
    local pitch = math.max(1, math.floor(math.min(41 * scale, math.sqrt(available * vsy * 0.4 / count))))
    local columns = math.min(count, math.max(1, math.floor(available / pitch)))
    local left = math.floor((vsx - columns * pitch) / 2)
    local bottom = math.floor((cargo and 48 or 4) * scale)
    return left, bottom, left + columns * pitch, bottom + math.ceil(count / columns) * pitch, columns, pitch
end

function ui.DrawUnitGrid(ids, counts, left, bottom, right, top, columns, pitch)
    ui.Panel(left, bottom, right, top)
    local pad = math.ceil(pitch * 0.095) * ui.iconFrame
    local size, inset = pitch * 0.31, math.min(3, pitch * 0.08)
    ui.BeginText()
    for i, id in ipairs(ids) do
        local x = left + (i - 1) % columns * pitch
        local y = bottom + math.floor((i - 1) / columns) * pitch
        color(1, 1, 1, 1)
        ui.IconRect(ui.Icon(id), x + pad, y + pad, x + pitch - pad, y + pitch - pad)
        if counts[id] > 1 then
            local label = tostring(counts[id])
            color(0.035, 0.048, 0.06, 0.95)
            rect(x + pitch - ui.Width(label, size) - 2*inset, y, x + pitch, y + size + inset)
            ui.Text(label, x + pitch - inset, y + (size + inset) * 0.5, size, "rv", ui.text)
        end
    end
    ui.EndText()
    color(1, 1, 1, 1)
end

return ui
