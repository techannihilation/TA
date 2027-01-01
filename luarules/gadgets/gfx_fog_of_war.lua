function gadget:GetInfo()
    return {
        name = "Fog of War rendering",
        desc = "Draw the selected ally team's known terrain before unit icons",
        author = "Tech Annihilation contributors",
        layer = -9,
        enabled = true,
    }
end

if gadgetHandler:IsSyncedCode() or not Spring.GetModOptions().mo_fogofwar or not gl.RenderToTexture then
    return false
end

local grid = VFS.Include("common/fog_view.lua")
local mapX, mapZ = Game.mapSizeX, Game.mapSizeZ
local cellSize, width, height = grid.size, grid.width, grid.height
local world, minimap, history, overview
local terrainDepth, sceneDepth
local depthWidth, depthHeight
local previous, count, boxes = nil, 0, {}
local coverage = {}
local seenLeft, seenTop, seenRight, seenBottom
local skipFog = false
local drawAfterWater = false
local border, worldVAO, borderVisible
-- Keep the frame level with the original northwest corner, even after terraforming.
local borderHeight = math.max(0, Spring.GetGroundOrigHeight(0, 0))
local empty = {}
local stateBits = GL.ENABLE_BIT + GL.COLOR_BUFFER_BIT + GL.DEPTH_BUFFER_BIT
    + GL.CURRENT_BIT + GL.TEXTURE_BIT + GL.POLYGON_BIT
local shaderSource = VFS.LoadFile("shaders/GLSL/fog_of_war.frag.glsl")

local function makeShader(isWorld)
    local prefix = "#version 150 compatibility\n"
    if isWorld then
        prefix = "#version 420 core\n#define WORLD\n#define CLIP_ZERO_TO_ONE "
            .. (Platform.glSupportClipSpaceControl and "1\n" or "0\n")
    end
    local shader = gl.CreateShader({
        vertex = prefix .. [[
            out vec2 uv;
            void main() {
            #ifdef WORLD
                uv = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
                gl_Position = vec4(uv * 2.0 - 1.0, 0.0, 1.0);
            #else
                uv = gl_MultiTexCoord0.st;
                gl_Position = gl_ModelViewProjectionMatrix * gl_Vertex;
            #endif
            }
        ]],
        fragment = prefix .. "#define MAX_BOXES " .. #Spring.GetAllyTeamList() .. "\n" .. shaderSource,
        uniformInt = {history = 0, source = 1, sceneDepth = 2},
        uniform = {mapSize = {mapX, mapZ}, cellSize = cellSize, borderHeight = borderHeight},
    })
    assert(shader, gl.GetShaderLog())
    local result = {id = shader}
    for _, key in ipairs({"boxCount", "overview", "inverseViewProjection", "viewProjection", "eye", "afterWater"}) do
        result[key] = gl.GetUniformLocation(shader, key)
    end
    return result
end

-- Map features write depth like units. Hide unexplored features before they
-- enter the model pass so a tree cannot cut a hole in the black terrain.
local hidden, byCell = {}, {}
local function hideFeature(id)
    if Spring.GetFeatureNoDraw(id) then return end
    local x, _, z = Spring.GetFeaturePosition(id)
    if not x or (GG.Fog and GG.Fog.IsScouted(x, z)) then return end
    local index = math.floor(z / cellSize) * width + math.floor(x / cellSize)
    hidden[id] = index
    byCell[index] = byCell[index] or {}
    byCell[index][id] = true
    Spring.SetFeatureNoDraw(id, true)
end

local function restoreFeatures()
    for id in pairs(hidden) do Spring.SetFeatureNoDraw(id, false) end
    hidden, byCell = {}, {}
end

function gadget:FeatureCreated(id)
    if previous then hideFeature(id) end
end

function gadget:FeatureDestroyed(id)
    local index = hidden[id]
    if index then
        byCell[index][id] = nil
        hidden[id] = nil
    end
end

local function updateFeatures(cells, reset)
    if reset then
        restoreFeatures()
        for _, id in ipairs(Spring.GetAllFeatures()) do hideFeature(id) end
    else
        for i = count + 1, #cells do
            local index = cells[i]
            if byCell[index] then
                for id in pairs(byCell[index]) do
                    Spring.SetFeatureNoDraw(id, false)
                    hidden[id] = nil
                end
                byCell[index] = nil
            end
        end
    end
end

-- The red channel is actual ground LOS history. The start box and known
-- starting deposits are deliberately absent from this public texture.
local function addCells(cells, first)
    for i = first, #cells do
        local index = cells[i]
        local x, z = index % width, math.floor(index / width)
        seenLeft, seenTop = math.min(seenLeft, x), math.min(seenTop, z)
        seenRight, seenBottom = math.max(seenRight, x), math.max(seenBottom, z)
        gl.Vertex(x + 0.5, z + 0.5)
    end
end

local function upload(cells, reset)
    gl.PushAttrib(stateBits + GL.POINT_BIT)
    gl.Blending(false)
    gl.DepthTest(false)
    gl.Texture(false)
    if reset then
        seenLeft, seenTop, seenRight, seenBottom = width, height, -1, -1
        gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 1)
    end
    gl.Translate(-1, -1, 0)
    gl.Scale(2 / width, 2 / height, 1)
    gl.Color(1, 0, 0, 1)
    gl.PointSize(1)
    gl.BeginEnd(GL.POINTS, addCells, cells, reset and 1 or count + 1)
    gl.PopAttrib()
end

local function beginMask(shader, source, blend)
    gl.PushAttrib(stateBits)
    gl.Culling(false)
    gl.DepthMask(false)
    gl.DepthTest(false)
    gl.Blending(blend and GL.SRC_ALPHA or GL.ONE, blend and GL.ONE_MINUS_SRC_ALPHA or GL.ZERO)
    gl.Texture(0, history)
    gl.Texture(1, source)
    gl.UseShader(shader.id)
    -- Deployment rectangles only change when switching perspectives.
    if shader.boxes ~= boxes then
        gl.UniformInt(shader.boxCount, #boxes)
        for i, box in ipairs(boxes) do
            gl.Uniform("startBoxes[" .. (i - 1) .. "]", unpack(box))
        end
        shader.boxes = boxes
    end
end

local function endMask()
    gl.UseShader(0)
    for unit = 2, 0, -1 do gl.Texture(unit, false) end
    gl.PopAttrib()
end

-- The info window has an independent copy of the map image. Publish a
-- filtered preview rather than letting it display the unmodified SMF.
local function drawOverview()
    beginMask(minimap, "$minimap", false)
    gl.UniformInt(minimap.overview, 1)
    gl.TexRect(-1, -1, 1, 1, 0, 0, 1, 1)
    endMask()
end

local function drawBorder()
    gl.DepthTest(false)
    gl.Blending(GL.ONE, GL.ONE_MINUS_SRC_ALPHA)
    gl.UseShader(border.id)
    gl.UniformMatrix(border.matrix, "viewprojection")
    gl.Uniform(border.viewport, Spring.GetViewGeometry())
    worldVAO:DrawArrays(GL.TRIANGLE_STRIP, 10)
end

function gadget:Initialize()
    worldVAO = assert(gl.GetVAO())
    local id = gl.CreateShader({
        vertex = VFS.LoadFile("shaders/GLSL/fog_border.vert.glsl"),
        fragment = VFS.LoadFile("shaders/GLSL/fog_border.frag.glsl"),
        uniform = {
            mapSize = {mapX, mapZ},
            borderHeight = borderHeight,
        },
    })
    assert(id, gl.GetShaderLog())
    border = {
        id = id,
        matrix = gl.GetUniformLocation(id, "viewProjection"),
        viewport = gl.GetUniformLocation(id, "viewport"),
    }
    world, minimap = makeShader(true), makeShader(false)
    history = assert(gl.CreateTexture(width, height, {
        format = GL.R8, fbo = true, min_filter = GL.LINEAR, mag_filter = GL.LINEAR,
        wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE,
    }))
    assert(gl.PublishTexture("taScouted", history))
    overview = assert(gl.CreateTexture(256, 256, {
        fbo = true, min_filter = GL.LINEAR, mag_filter = GL.LINEAR,
        wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE,
    }))
    assert(gl.PublishTexture("taFogOverview", overview))
end

function gadget:DrawGenesis()
    local cells = empty
    boxes = empty
    if GG.Fog then cells, boxes = GG.Fog.GetGrid() end
    local reset = previous ~= cells or #cells < count
    if reset or count ~= #cells then
        -- Discoveries can fill a hole, but only a reset can hide known cells.
        if reset or not coverage.known then coverage.left = nil end
        updateFeatures(cells, reset)
        gl.RenderToTexture(history, upload, cells, reset)
        previous, count = cells, #cells
        -- F4 still needs real scouting history even when terrain is fully known.
        skipFog = GG.Fog and GG.Fog.IsMapExplored()
        if not skipFog then gl.RenderToTexture(overview, drawOverview) end
    end
end

-- Bound the entire view, including high ground between the corner rays.
-- The shader projects submerged samples onto y=0. Everything it tests is
-- therefore between the near plane and sea level, even during terraforming.
-- Extend to the lowest reported seabed to stay away from sky at map edges.
local near = Platform.glSupportClipSpaceControl and 0 or -1
local function cameraBounds(w, h, bottom)
    if w <= 0 or h <= 0 or gl.GetMapRendering("voidGround") or gl.GetMapRendering("voidWater") then return end
    local m = {gl.GetMatrixData("viewprojectioninverse")}
    local left, top, right, back = mapX, mapZ, 0, 0
    -- Include an extra pixel for multisampling and numerical roundoff.
    for i = -1, 1, 2 do
        for j = -1, 1, 2 do
            local u, v = i * (1 + 2 / w), j * (1 + 2 / h)
            local x = m[1] * u + m[5] * v + m[13]
            local y = m[2] * u + m[6] * v + m[14]
            local z = m[3] * u + m[7] * v + m[15]
            local a = m[4] * u + m[8] * v + m[16]
            local nw, fw = a + near * m[12], a + m[12]
            if not (nw > 0 and fw > 0 and y + near * m[10] > 0 and y + m[10] < bottom * fw) then return end
            -- Solve (y + depth * m[10]) / (a + depth * m[12]) = bottom.
            local depth = (bottom * a - y) / (m[10] - bottom * m[12])
            local bw = a + depth * m[12]
            local nx, nz = (x + near * m[9]) / nw, (z + near * m[11]) / nw
            local bx, bz = (x + depth * m[9]) / bw, (z + depth * m[11]) / bw
            if not (nx > 0 and nx < mapX and nz > 0 and nz < mapZ
                and bx > 0 and bx < mapX and bz > 0 and bz < mapZ) then return end
            left, top = math.min(left, nx, bx), math.min(top, nz, bz)
            right, back = math.max(right, nx, bx), math.max(back, nz, bz)
        end
    end
    return left, top, right, back
end

local function viewCoverage(l, t, r, b)
    if not l or not GG.Fog then return end
    if #boxes == 0 and count == 0 then return "hidden" end
    -- The start box and scouted cells fade separately. Require one source
    -- to cover the whole rectangle plus the shader's half-cell filter.
    local pad = cellSize * 0.5
    l, t, r, b = l - pad, t - pad, r + pad, b + pad
    local touchesBox = false
    for i = 1, #boxes do
        local box = boxes[i]
        if l >= box[1] and t >= box[2] and r <= box[3] and b <= box[4] then return "clear" end
        if l < box[3] and r > box[1] and t < box[4] and b > box[2] then touchesBox = true end
    end
    l, t = math.floor(l / cellSize), math.floor(t / cellSize)
    r, b = math.floor(r / cellSize), math.floor(b / cellSize)
    -- Reject distant views in constant time, even while the camera moves.
    if not touchesBox and (count == 0 or r < seenLeft or b < seenTop or l > seenRight or t > seenBottom) then
        return "hidden"
    end
    if l ~= coverage.left or t ~= coverage.top or r ~= coverage.right or b ~= coverage.bottom then
        coverage.left, coverage.top, coverage.right, coverage.bottom = l, t, r, b
        coverage.known = GG.Fog.AreCellsScouted(l, t, r, b)
    end
    if coverage.known then return "clear" end
end

local function depthTexture(w, h)
    return assert(gl.CreateTexture(w, h, {
        format = GL.DEPTH_COMPONENT24, min_filter = GL.NEAREST, mag_filter = GL.NEAREST,
        wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE,
    }))
end

local function deleteDepthTextures()
    if terrainDepth then gl.DeleteTexture(terrainDepth) end
    if sceneDepth then gl.DeleteTexture(sceneDepth) end
    terrainDepth, sceneDepth = nil, nil
end

local function drawWorldMask(afterWater)
    beginMask(world, terrainDepth, true)
    gl.UniformMatrix(world.inverseViewProjection, "viewprojectioninverse")
    gl.UniformInt(world.afterWater, afterWater and 1 or 0)
    if afterWater then
        gl.Texture(2, sceneDepth)
        gl.UniformMatrix(world.viewProjection, "viewprojection")
    end
    gl.Uniform(world.eye, Spring.GetCameraPosition())
    worldVAO:DrawArrays(GL.TRIANGLES, 3)
    if borderVisible then drawBorder() end
    endMask()
end

function gadget:DrawWorldPreUnit()
    drawAfterWater = false
    local w, h, x, y = Spring.GetViewGeometry()
    local initial, _, current = Spring.GetGroundExtremes()
    local l, t, r, b = cameraBounds(w, h, math.min(0, initial, current))
    borderVisible = not l
    if skipFog then return end
    local view = viewCoverage(l, t, r, b)
    if view == "clear" then return end
    -- Match Recoil's HasVisibleWater each frame, including after terraforming.
    -- On dry ground mask the terrain before models, avoiding a second depth copy.
    drawAfterWater = current < 0 and not gl.GetMapRendering("voidWater")
    if view == "hidden" and not drawAfterWater then
        gl.PushAttrib(GL.COLOR_BUFFER_BIT + GL.SCISSOR_BIT)
        gl.Scissor(0, 0, w, h)
        gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 1)
        gl.PopAttrib()
        return
    end
    if w ~= depthWidth or h ~= depthHeight then
        deleteDepthTextures()
        terrainDepth = depthTexture(w, h)
        depthWidth, depthHeight = w, h
    end
    gl.CopyToTexture(terrainDepth, 0, 0, x, y, w, h)
    gl.Texture(false)
    if not drawAfterWater then drawWorldMask(false) end
end

-- Water is drawn after models. Compare matching depth resolves to preserve
-- foreground models without exposing terrain between MSAA samples.
function gadget:DrawWorld()
    if drawAfterWater then
        drawAfterWater = false
        local w, h, x, y = Spring.GetViewGeometry()
        sceneDepth = sceneDepth or depthTexture(w, h)
        gl.CopyToTexture(sceneDepth, 0, 0, x, y, w, h)
        gl.Texture(false)
        drawWorldMask(true)
    elseif skipFog and borderVisible then
        -- Fully explored maps have no mask to share state with.
        borderVisible = false
        gl.PushAttrib(stateBits)
        gl.DepthMask(false)
        gl.Culling(false)
        drawBorder()
        endMask()
    end
end

function gadget:DrawInMiniMapBackground(w, h)
    if skipFog then return end
    beginMask(minimap, "$minimap", true)
    gl.UniformInt(minimap.overview, 0)
    gl.PushMatrix()
    gl.Translate(w * 0.5, h * 0.5, 0)
    gl.Scale(w, h, 1)
    gl.Rotate(math.deg(Spring.GetMiniMapRotation()), 0, 0, 1)
    gl.TexRect(-0.5, -0.5, 0.5, 0.5)
    gl.PopMatrix()
    endMask()
end

function gadget:Shutdown()
    restoreFeatures()
    if worldVAO then worldVAO:Delete() end
    if border then gl.DeleteShader(border.id) end
    if world then gl.DeleteShader(world.id) end
    if minimap then gl.DeleteShader(minimap.id) end
    if history then gl.DeleteTexture(history) end
    if overview then gl.DeleteTexture(overview) end
    deleteDepthTextures()
end
