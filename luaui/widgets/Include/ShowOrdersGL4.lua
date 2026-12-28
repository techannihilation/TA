-- Two instanced draws share the interpolated unit positions in Recoil's SSBO.
-- Only changing an order or a factory tile requires an instance upload.
local function releaseBuffers(batch)
    if batch.vao then batch.vao:Delete() end
    if batch.vbo then batch.vbo:Delete() end
    batch.vao, batch.vbo, batch.capacity = nil, nil, 0
end

local function init(batch, name, uniforms)
    local path = "LuaUI/Widgets/Shaders/" .. name
    local model = gl.GetEngineModelUniformDataDef():match("{(.-)}")
    local header = "#version 430 compatibility\nstruct Model {" .. model .. [[};
        layout(std140, binding = 1) readonly buffer Models { Model models[]; };
    ]]
    batch.shader = gl.CreateShader({
        vertex = header .. assert(VFS.LoadFile(path .. ".vert.glsl")),
        fragment = assert(VFS.LoadFile(path .. ".frag.glsl")),
    })
    if not batch.shader then error(name .. ": " .. gl.GetShaderLog()) end
    for _, key in ipairs(uniforms) do
        batch[key] = gl.GetUniformLocation(batch.shader, key)
    end
end

local function upload(batch, count)
    batch.count = count
    for i = #batch.ids, count + 1, -1 do batch.ids[i] = nil end
    if count == 0 then return end
    if count > batch.capacity then
        local size = math.max(64, count, 2 * batch.capacity)
        releaseBuffers(batch)
        batch.vbo = assert(gl.GetVBO(GL.ARRAY_BUFFER, true))
        batch.vbo:Define(size, batch.layout)
        batch.vao = assert(gl.GetVAO())
        batch.vao:AttachInstanceBuffer(batch.vbo)
        batch.capacity = size
    end
    batch.vbo:InstanceDataFromUnitIDs(batch.ids, 0)
    batch.vbo:Upload(batch.data, 1, 0, 1, count * batch.layout[2].size)
    if batch.dest then batch.vbo:Upload(batch.dest, 2, 0, 1, count * 4) end
end

local lines = {
    ids = {}, data = {}, dest = {}, count = 0, capacity = 0,
    layout = {
        {id = 0, name = "instanceData", size = 4, type = GL.UNSIGNED_INT},
        {id = 1, name = "origin", size = 4},
        {id = 2, name = "destination", size = 4},
    },
}
local icons = {
    ids = {}, data = {}, count = 0, capacity = 0,
    layout = {
        {id = 0, name = "instanceData", size = 4, type = GL.UNSIGNED_INT},
        {id = 1, name = "cell", size = 3},
    },
}

local renderer = {lines = lines, icons = icons, upload = upload}

function renderer.initialize()
    init(lines, "showOrders", {})
    init(icons, "showOrdersFactory", {"viewProjection", "viewport", "layoutPx"})
end

function renderer.shutdown()
    for _, batch in ipairs({lines, icons}) do
        releaseBuffers(batch)
        if batch.shader then gl.DeleteShader(batch.shader) end
    end
    if icons.texture then gl.DeleteTexture(icons.texture) end
end

function renderer.drawLines()
    if lines.count == 0 then return end
    gl.DepthTest(false)
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
    gl.UseShader(lines.shader)
    gl.LineWidth(1)
    lines.vao:DrawArrays(GL.LINES, 2, 0, lines.count)
    gl.UseShader(0)
end

function renderer.paintAtlas(columns, tileSize, paint)
    local size = columns * tileSize
    if icons.size ~= size then
        if icons.texture then gl.DeleteTexture(icons.texture) end
        icons.texture = assert(gl.CreateTexture(size, size, {
            fbo = true, min_filter = GL.NEAREST, mag_filter = GL.NEAREST,
            wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE,
        }))
        icons.size = size
    end
    gl.RenderToTexture(icons.texture, function()
        gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 1)
        gl.Translate(-1, -1, 0)
        gl.Scale(2 / size, 2 / size, 1)
        paint(columns, tileSize)
    end)
end

function renderer.drawIcons(width, height, pitch, tileSize, columns)
    if icons.count == 0 then return end
    gl.Texture(0, icons.texture)
    gl.UseShader(icons.shader)
    gl.UniformMatrix(icons.viewProjection, "viewprojection")
    gl.Uniform(icons.viewport, width, height)
    gl.Uniform(icons.layoutPx, pitch, tileSize, columns)
    icons.vao:DrawArrays(GL.TRIANGLE_STRIP, 4, 0, icons.count)
    gl.UseShader(0)
    gl.Texture(0, false)
end

return renderer
