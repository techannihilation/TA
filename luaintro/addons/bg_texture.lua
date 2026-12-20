if addon.InGetInfo then
    return {
        name = "LoadTexture",
        desc = "Classic loading artwork",
        author = "jK, TechA contributors",
        license = "GPL2",
        layer = 2,
        enabled = true,
    }
end

local texture = "bitmaps/loadpictures/arm_commander.jpg"
local aspect
local color, vertex = gl.Color, gl.Vertex

-- Extend the dark sky to the left on ultrawide displays. Keep the commander's
-- head in frame and use the full height of the artwork at every aspect ratio.
local function shade(left)
    color(0.018, 0.031, 0.05, 0.84)
    vertex(0, 0)
    color(0.018, 0.031, 0.05, 0)
    vertex(0.59, 0)
    vertex(0.59, 1)
    color(0.018, 0.031, 0.05, 0.84)
    vertex(0, 1)
    if left > 0 then
        color(0.018, 0.031, 0.05, 1)
        vertex(left, 0)
        color(0.018, 0.031, 0.05, 0)
        vertex(left+0.12, 0)
        vertex(left+0.12, 1)
        color(0.018, 0.031, 0.05, 1)
        vertex(left, 1)
    end
    color(0.012, 0.021, 0.035, 0.98)
    vertex(0, 0)
    vertex(1, 0)
    color(0.012, 0.021, 0.035, 0)
    vertex(1, 0.27)
    vertex(0, 0.27)
end

function addon.DrawLoadScreen()
    if not aspect then
        local info = gl.TextureInfo(texture)
        if not info then return end
        aspect = info.xsize / info.ysize
    end
    local w, h = gl.GetViewSizes()
    local span = aspect * h / w
    local left = (1 - span) * (span > 1 and 0.40 or 1)
    if left > 0 then
        color(0.018, 0.031, 0.05, 1)
        gl.Rect(0, 0, left, 1)
    end
    color(1, 1, 1, 1)
    gl.Texture(texture)
    gl.TexRect(left, 0, left + span, 1)
    gl.Texture(false)
    gl.BeginEnd(GL.QUADS, shade, left)
    color(1, 1, 1, 1)
end

function addon.Shutdown()
    gl.DeleteTexture(texture)
end
