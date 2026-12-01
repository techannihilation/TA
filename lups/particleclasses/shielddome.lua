local ShieldDome = {}
ShieldDome.__index = ShieldDome

local mesh, shader, resolveMode, inverseSize, maskWeight
local contourShader, contourTexel, contourLimit
local buffer, surface, priorityDepth, sceneDepth
local targetWidth, targetHeight
local bodies, flashes, ranges = {}, {}, {}
local drawFramebuffer = 0x8CA9 -- GL_DRAW_FRAMEBUFFER
local viewport = 0x0BA2 -- GL_VIEWPORT
local rgba16f = 0x881A -- GL_RGBA16F
local depth24 = 0x81A6 -- GL_DEPTH_COMPONENT24
local cameraX, cameraY, cameraZ, drawFrame
local hitFrames = 9
local flare = "bitmaps/flare.tga"

function ShieldDome.GetInfo()
    return {name = "ShieldDome", desc = "Translucent geodesic shield surface", layer = -34, shader = true, fbo = true, ctt = true}
end

-- The honeycomb is the dual of this triangular mesh. Each triangle provides
-- three half-edges from its center to its edge midpoints.
local function buildMesh()
    local t = (1 + math.sqrt(5)) / 2
    local points = {
        {-1,t,0}, {1,t,0}, {-1,-t,0}, {1,-t,0}, {0,-1,t}, {0,1,t},
        {0,-1,-t}, {0,1,-t}, {t,0,-1}, {t,0,1}, {-t,0,-1}, {-t,0,1},
    }
    local faces = {
        {1,12,6}, {1,6,2}, {1,2,8}, {1,8,11}, {1,11,12},
        {2,6,10}, {6,12,5}, {12,11,3}, {11,8,7}, {8,2,9},
        {4,10,5}, {4,5,3}, {4,3,7}, {4,7,9}, {4,9,10},
        {5,10,6}, {3,5,12}, {7,3,11}, {9,7,8}, {10,9,2},
    }
    local steps = 6
    gl.BeginEnd(GL.TRIANGLES, function()
        for _, face in ipairs(faces) do
            local a, b, c = points[face[1]], points[face[2]], points[face[3]]
            local function vertex(i, j)
                local u, v = i / steps, j / steps
                local w = 1 - u - v
                local x = w*a[1] + u*b[1] + v*c[1]
                local y = w*a[2] + u*b[2] + v*c[2]
                local z = w*a[3] + u*b[3] + v*c[3]
                local length = math.sqrt(x*x + y*y + z*z)
                gl.Vertex(x / length, y / length, z / length)
            end
            local function triangle(i0, j0, i1, j1, i2, j2)
                gl.TexCoord(1, 0, 0)
                vertex(i0, j0)
                gl.TexCoord(0, 1, 0)
                vertex(i1, j1)
                gl.TexCoord(0, 0, 1)
                vertex(i2, j2)
            end
            for i = 0, steps - 1 do
                for j = 0, steps - i - 1 do
                    triangle(i, j, i+1, j, i, j+1)
                    if i+j < steps-1 then
                        triangle(i+1, j, i+1, j+1, i, j+1)
                    end
                end
            end
        end
    end)
end

function ShieldDome.Initialize()
    shader = gl.CreateShader({
        vertex = [[
            varying vec3 bary;
            varying vec4 tint;
            varying float seamOpacity;
            void main() {
                vec4 eye = gl_ModelViewMatrix * gl_Vertex;
                vec3 normal = normalize(gl_NormalMatrix * gl_Vertex.xyz);
                vec3 view = normalize(-eye.xyz);
                float rim = 1.0 - abs(dot(normal, view));
                float sky = max(dot(gl_Vertex.xyz, vec3(-0.49, 0.78, 0.39)), 0.0);
                float sheen = sky * sky * sky * sky;
                float selected = gl_Color.a;
                float opacity = 0.007 + 0.028 * sheen
                    + (0.22 + 0.40 * selected) * rim * rim * rim;
                tint = vec4(mix(gl_Color.rgb, vec3(0.82, 0.95, 1.0),
                    0.18 + 0.38 * sheen + 0.18 * selected), opacity);
                seamOpacity = 0.105 + 0.17 * selected;
                bary = gl_MultiTexCoord0.xyz;
                gl_Position = gl_ProjectionMatrix * eye;
            }
        ]],
        fragment = [[
            uniform int surfaceMode;
            uniform vec4 maskWeight;
            uniform sampler2D sceneDepth;
            uniform vec2 inverseSize;
            varying vec3 bary;
            varying vec4 tint;
            varying float seamOpacity;
            void main() {
                // Take derivatives before discarding fragments at terrain edges.
                vec3 delta = bary - bary.yzx;
                vec3 footprint = max(fwidth(delta), vec3(0.00001));
                if (surfaceMode != 0 &&
                    gl_FragCoord.z > texture2D(sceneDepth, gl_FragCoord.xy * inverseSize).r) discard;
                if (surfaceMode == 2) {
                    gl_FragDepth = gl_FragCoord.z;
                    gl_FragColor = maskWeight;
                    return;
                }
                // Only the two largest barycentric weights meet on a cell wall.
                // Discarding the other bisectors joins the walls into hexagons.
                vec3 pixels = abs(delta) / footprint;
                float distancePx = bary.z <= min(bary.x, bary.y) ? pixels.x
                    : (bary.x <= bary.y ? pixels.y : pixels.z);
                float seam = 1.0 - smoothstep(0.20, 1.25, distancePx);
                float density = max(footprint.x, max(footprint.y, footprint.z));
                seam *= 1.0 - smoothstep(0.18, 0.75, density);
                float opacity = min(1.0, 1.5 * (tint.a + seam * seamOpacity));
                // Private depth picks the strongest contribution at every visible pixel.
                gl_FragDepth = surfaceMode == 1 ? 1.0 - opacity : gl_FragCoord.z;
                gl_FragColor = vec4(tint.rgb, opacity);
            }
        ]],
    })
    if not shader then
        Spring.Echo("ShieldDome shader: " .. gl.GetShaderLog())
        return false
    end
    contourShader = gl.CreateShader({
        vertex = [[
            varying vec2 uv;
            void main() {
                uv = gl_MultiTexCoord0.xy;
                gl_Position = gl_Vertex;
            }
        ]],
        fragment = [[
            uniform sampler2D coverage;
            uniform vec2 texel;
            uniform vec2 upperLimit;
            varying vec2 uv;
            vec4 mask(vec2 offset) {
                return texture2D(coverage, clamp(uv + offset, 0.5 * texel, upperLimit));
            }
            void main() {
                vec4 center = mask(vec2(0.0));
                if (all(equal(center, mask(vec2(texel.x, 0.0)))) &&
                    all(equal(center, mask(vec2(-texel.x, 0.0)))) &&
                    all(equal(center, mask(vec2(0.0, texel.y)))) &&
                    all(equal(center, mask(vec2(0.0, -texel.y))))) discard;
                gl_FragColor = vec4(0.65, 1.0, 0.96, 1.0);
            }
        ]],
    })
    if not contourShader then
        Spring.Echo("ShieldDome contour shader: " .. gl.GetShaderLog())
        return false
    end
    contourTexel = gl.GetUniformLocation(contourShader, "texel")
    contourLimit = gl.GetUniformLocation(contourShader, "upperLimit")
    maskWeight = gl.GetUniformLocation(shader, "maskWeight")
    resolveMode = gl.GetUniformLocation(shader, "surfaceMode")
    inverseSize = gl.GetUniformLocation(shader, "inverseSize")
    mesh = gl.CreateList(buildMesh)
end

local function releaseBuffer()
    if buffer then gl.DeleteFBO(buffer) end
    if surface then gl.DeleteTexture(surface) end
    if priorityDepth then gl.DeleteRBO(priorityDepth) end
    if sceneDepth then gl.DeleteTexture(sceneDepth) end
    buffer, surface, priorityDepth, sceneDepth = nil, nil, nil, nil
end

local function prepareBuffer(w, h)
    -- Water passes may use a smaller viewport every frame. Reuse the
    -- lower-left portion of the main target instead of reallocating it.
    if targetWidth and w <= targetWidth and h <= targetHeight then return buffer end
    w, h = math.max(w, targetWidth or 0), math.max(h, targetHeight or 0)
    releaseBuffer()
    targetWidth, targetHeight = w, h
    surface = gl.CreateTexture(w, h, {format = rgba16f, min_filter = GL.NEAREST, mag_filter = GL.NEAREST})
    sceneDepth = gl.CreateTexture(w, h, {format = depth24, min_filter = GL.NEAREST, mag_filter = GL.NEAREST})
    priorityDepth = gl.CreateRBO(w, h, {format = depth24})
    if surface and sceneDepth and priorityDepth then
        buffer = gl.CreateFBO({color0 = surface, depth = priorityDepth})
        if buffer and gl.IsValidFBO(buffer) then return buffer end
    end
    releaseBuffer()
    Spring.Echo("ShieldDome: could not allocate the overlap buffer at " .. w .. "x" .. h)
end

function ShieldDome.ViewResize()
    targetWidth, targetHeight = nil, nil
    releaseBuffer()
end

function ShieldDome.Finalize()
    ShieldDome.ViewResize()
    if mesh then gl.DeleteList(mesh) end
    if shader then gl.DeleteShader(shader) end
    if contourShader then gl.DeleteShader(contourShader) end
end

function ShieldDome.Create(options)
    options.worldspace = true
    options.dieGameFrame = math.huge
    return setmetatable(options, ShieldDome)
end

function ShieldDome:Destroy()
    -- Mesh and shader are owned by the particle class.
end

function ShieldDome:Visible()
    if not self.visibleToMyAllyTeam then return false end
    local x, y, z = Spring.GetUnitViewPosition(self.unit)
    if not x then return false end
    local pos = self.pos
    if pos[1] ~= 0 or pos[2] ~= 0 or pos[3] ~= 0 then
        local fx, fy, fz, rx, ry, rz, ux, uy, uz = Spring.GetUnitDirection(self.unit)
        if not fx then return false end
        x = x - rx * pos[1] + ux * pos[2] + fx * pos[3]
        y = y - ry * pos[1] + uy * pos[2] + fy * pos[3]
        z = z - rz * pos[1] + uz * pos[2] + fz * pos[3]
    end
    self.x, self.y, self.z = x, y, z
    return Spring.IsSphereInView(x, y, z, self.size + 32)
end

function ShieldDome.BeginDraw()
    cameraX, cameraY, cameraZ = Spring.GetCameraPosition()
    drawFrame = Spring.GetGameFrame() + Spring.GetFrameTimeOffset()
end

local function drawHits(hits, radius)
    gl.UseShader(0)
    gl.Culling(false)
    gl.Blending(GL.SRC_ALPHA, GL.ONE)
    gl.Texture(flare)
    for i = 1, #hits do
        local hit = hits[i]
        local fade = 1 - math.max(0, drawFrame - hit.frame) / hitFrames
        if fade > 0 then
            local size = math.min(64, math.max(15, radius * 0.10)) * (1.3 - 0.3 * fade)
            if Spring.IsSphereInView(hit.x, hit.y, hit.z, size) then
                gl.PushMatrix()
                gl.Translate(hit.x, hit.y, hit.z)
                gl.Billboard()
                gl.Color(0.82, 0.95, 1, fade)
                gl.TexRect(-size, -size, size, size)
                gl.PopMatrix()
            end
        end
    end
    gl.Texture(false)
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
end

function ShieldDome:Draw()
    local enabled, power = Spring.GetUnitShieldState(self.unit, self.shieldWeaponNum)
    if self.lastHitSlot and drawFrame - self.hits[self.lastHitSlot].frame < hitFrames then
        flashes[#flashes + 1] = self
    end
    local selected = Spring.IsUnitSelected(self.unit)
    if selected then ranges[#ranges + 1] = self end
    if not enabled or enabled == 0 then return end

    local charge = 1
    if self.shieldCapacity > 0 then
        charge = math.min(1, math.max(0, power / self.shieldCapacity))
    end
    local full, empty = self.colormap1[1], self.colormap1[2]
    self.red = empty[1] + charge * (full[1] - empty[1])
    self.green = empty[2] + charge * (full[2] - empty[2])
    self.blue = empty[3] + charge * (full[3] - empty[3])
    self.selected = selected
    bodies[#bodies + 1] = self
end

local function drawMesh(fx)
    local x, y, z, r = fx.x, fx.y, fx.z, fx.size
    local dx, dy, dz = cameraX - x, cameraY - y, cameraZ - z
    gl.Culling(dx*dx + dy*dy + dz*dz < r*r and GL.FRONT or GL.BACK)
    gl.PushMatrix()
    gl.Translate(x, y, z)
    gl.Scale(r, r, r)
    gl.CallList(mesh)
    gl.PopMatrix()
end

local function drawBody(fx)
    gl.Color(fx.red, fx.green, fx.blue, fx.selected and 1 or 0)
    drawMesh(fx)
end

local function drawMergedBodies(x, y, w, h)
    local previous = gl.RawBindFBO(buffer, drawFramebuffer)
    gl.Viewport(0, 0, w, h)
    gl.Blending(false)
    gl.DepthTest(GL.LESS)
    gl.DepthMask(true)
    gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 0)
    gl.Clear(GL.DEPTH_BUFFER_BIT, 1)
    gl.Texture(0, sceneDepth)
    gl.UniformInt(resolveMode, 1)
    gl.Uniform(inverseSize, 1/targetWidth, 1/targetHeight)
    for i = 1, #bodies do drawBody(bodies[i]) end
    gl.RawBindFBO(nil, drawFramebuffer, previous)
    gl.Viewport(x, y, w, h)

    gl.UseShader(0)
    gl.Culling(false)
    gl.DepthMask(false)
    gl.DepthTest(false)
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
    gl.Color(1, 1, 1, 1)
    gl.Texture(0, surface)
    gl.MatrixMode(GL.PROJECTION)
    gl.PushMatrix()
    gl.LoadIdentity()
    gl.MatrixMode(GL.MODELVIEW)
    gl.PushMatrix()
    gl.LoadIdentity()
    gl.TexRect(-1, -1, 1, 1, 0, 0, w/targetWidth, h/targetHeight)
    gl.PopMatrix()
    gl.MatrixMode(GL.PROJECTION)
    gl.PopMatrix()
    gl.MatrixMode(GL.MODELVIEW)
    gl.Texture(0, false)
    gl.DepthTest(GL.LEQUAL)
end

-- Each selected sphere adds its own bit to a per-pixel coverage mask.
-- Changes in any bit trace that sphere's actual visible mesh, even inside
-- another selection. Binary fractions are exact in the shared RGBA16F target.
local function drawContours(x, y, w, h)
    for first = 1, #ranges, 32 do
        local previous = gl.RawBindFBO(buffer, drawFramebuffer)
        gl.Viewport(0, 0, w, h)
        gl.UseShader(shader)
        gl.UniformInt(resolveMode, 2)
        gl.Uniform(inverseSize, 1/targetWidth, 1/targetHeight)
        gl.Texture(0, sceneDepth)
        gl.DepthTest(false)
        gl.DepthMask(false)
        gl.AlphaTest(false)
        gl.Blending(GL.ONE, GL.ONE)
        gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 0)
        for i = first, math.min(first + 31, #ranges) do
            local index = i - first
            local channel = math.floor(index / 8)
            local bit = 2 ^ (index % 8 - 8)
            gl.Uniform(maskWeight, channel == 0 and bit or 0, channel == 1 and bit or 0,
                channel == 2 and bit or 0, channel == 3 and bit or 0)
            drawMesh(ranges[i])
        end
        gl.RawBindFBO(nil, drawFramebuffer, previous)
        gl.Viewport(x, y, w, h)
        gl.UseShader(contourShader)
        gl.Uniform(contourTexel, 1/targetWidth, 1/targetHeight)
        gl.Uniform(contourLimit, (w-0.5)/targetWidth, (h-0.5)/targetHeight)
        gl.Culling(false)
        gl.Blending(false)
        gl.Texture(0, surface)
        gl.TexRect(-1, -1, 1, 1, 0, 0, w/targetWidth, h/targetHeight)
        gl.Texture(0, false)
    end
    gl.UseShader(0)
    gl.DepthTest(GL.LEQUAL)
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
end

function ShieldDome.EndDraw()
    if #bodies == 0 and #flashes == 0 and #ranges == 0 then return end
    gl.PushAttrib(GL.COLOR_BUFFER_BIT + GL.DEPTH_BUFFER_BIT + GL.POLYGON_BIT)
    gl.Texture(false)
    gl.DepthMask(false)
    local x, y, w, h
    if #bodies > 1 or #ranges > 0 then
        x, y, w, h = gl.GetNumber(viewport, 4)
        if prepareBuffer(w, h) then
            gl.CopyToTexture(sceneDepth, 0, 0, x, y, w, h)
            gl.Texture(0, false)
        end
    end
    if #bodies > 0 then
        gl.UseShader(shader)
        if #bodies == 1 then
            gl.UniformInt(resolveMode, 0)
            drawBody(bodies[1])
        elseif buffer then
            drawMergedBodies(x, y, w, h)
        end
        gl.UseShader(0)
        gl.Culling(false)
        for i = #bodies, 1, -1 do bodies[i] = nil end
    end
    if #ranges > 0 then
        if buffer then drawContours(x, y, w, h) end
        for i = #ranges, 1, -1 do ranges[i] = nil end
    end
    for i = #flashes, 1, -1 do
        local fx = flashes[i]
        drawHits(fx.hits, fx.size)
        flashes[i] = nil
    end
    gl.PopAttrib()
    gl.Color(1, 1, 1, 1)
end

return ShieldDome
