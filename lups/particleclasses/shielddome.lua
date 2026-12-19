-- Visual inspiration: Flow Shield by Christian Oritz
-- https://pmnd.rs/blog/creating-flow-shield/
-- Independent GLSL implementation for Tech Annihilation.

local ShieldDome = {}
ShieldDome.__index = ShieldDome

local mesh, shader, resolveMode, inverseSize, maskWeight
local pulseState, sphere
local impactMatrix
local impactData = {0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0}
local contourShader, contourTexel, contourLimit
local buffer, surface, priorityDepth, sceneDepth
local targetWidth, targetHeight
local bodies, ranges = {}, {}
local drawFramebuffer = 0x8CA9 -- GL_DRAW_FRAMEBUFFER
local viewport = 0x0BA2 -- GL_VIEWPORT
local rgba8 = 0x8058 -- GL_RGBA8
local depth24 = 0x81A6 -- GL_DEPTH_COMPONENT24
local cameraX, cameraY, cameraZ, drawFrame
local rippleFrames, maxImpacts = 15, 4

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
    local steps = 7
    gl.BeginEnd(GL.TRIANGLES, function()
        for _, face in ipairs(faces) do
            local a, b, c = points[face[1]], points[face[2]], points[face[3]]
            local function vertex(i, j, bx, by, bz)
                local u, v = i / steps, j / steps
                local w = 1 - u - v
                local x = w*a[1] + u*b[1] + v*c[1]
                local y = w*a[2] + u*b[2] + v*c[2]
                local z = w*a[3] + u*b[3] + v*c[3]
                local length = math.sqrt(x*x + y*y + z*z)
                x, y, z = x / length, y / length, z / length
                -- A mesh vertex is a hex center. Quantize before hashing so
                -- shared centers get the same pulse across icosahedron faces.
                local seed = (math.floor(x*1024+0.5)*73 + math.floor(y*1024+0.5)*151
                    + math.floor(z*1024+0.5)*307) % 997 / 997
                gl.TexCoord(bx, by, bz, seed)
                gl.Vertex(x, y, z)
            end
            local function triangle(i0, j0, i1, j1, i2, j2)
                vertex(i0, j0, 1, 0, 0)
                vertex(i1, j1, 0, 1, 0)
                vertex(i2, j2, 0, 0, 1)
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
        uniformInt = {heightMap = 1},
        uniform = {heightScale = {1/(Game.mapSizeX + 8), 1/(Game.mapSizeZ + 8)}},
        vertex = [[
            uniform int surfaceMode;
            uniform sampler2D heightMap;
            uniform vec2 heightScale;
            uniform vec4 sphere;
            uniform vec2 pulseState; // idle phase, active wave count
            uniform mat4 impacts; // direction scaled by strength, normalized age
            varying vec3 bary, cellLight;
            varying vec3 ray, moment;
            varying float clearance;
            varying float spark;
            varying vec4 waveOffset, waveGain;
            varying vec4 tint;
            void main() {
                if (surfaceMode == 2) {
                    gl_Position = gl_ModelViewProjectionMatrix * vec4(sphere.xyz + gl_Vertex.xyz * sphere.w, 1.0);
                    return;
                }
                vec3 n = gl_Vertex.xyz;
                vec3 camera = (gl_ModelViewMatrixInverse[3].xyz - sphere.xyz) / sphere.w;
                vec3 view = camera - n;
                float facing = dot(n, normalize(view));
                // Leave room for a soft halo only near the silhouette. The
                // selection mask and the face towards the camera stay at 1:1.
                float skirt = (1.0 - smoothstep(0.25, 0.60, facing))
                    * smoothstep(1.05, 1.65, dot(camera, camera));
                vec3 pos = n * (1.0 + 0.055 * skirt);
                ray = camera - pos;
                moment = cross(camera, pos);
                vec3 world = sphere.xyz + pos * sphere.w;
                gl_Position = gl_ModelViewProjectionMatrix * vec4(world, 1.0);
                // Sample terrain per vertex, not per pixel. Height texels are
                // centered on the corners of the map's eight-elmo squares.
                float ground = texture2D(heightMap, (world.xz + 4.0) * heightScale).r;
                clearance = (world.y - ground) / sphere.w;

                // Keep idle flicker subtle and reserve bright cells for impacts.
                float seed = gl_MultiTexCoord0.w;
                float phase = pulseState.x;
                float beat = fract(phase * (5.0 + floor(seed * 6.0)) + seed);
                float pulse = 1.0 - smoothstep(0.04, 0.23, abs(beat - 0.5));
                bary = gl_MultiTexCoord0.xyz;
                cellLight = bary * (0.025 * pulse);

                // Interpolate signed chord distances, so a narrow crest can
                // travel smoothly between mesh vertices without trigonometry.
                spark = 0.0;
                waveOffset = vec4(0.0);
                waveGain = vec4(0.0);
                for (int i = 0; i < int(pulseState.y); ++i) {
                    vec4 hit = impacts[i];
                    float strength = length(hit.xyz);
                    float d = length(n - hit.xyz / strength);
                    float age = hit.w;
                    float radius = age * (0.52 + 0.64 * strength);
                    float gain = 0.38 + 0.62 * strength;
                    float flash = 1.0 - smoothstep(0.045, 0.34, d);
                    spark = max(spark, flash * (1.0 - age) * gain);
                    waveOffset[i] = (d - radius + 0.055 * (seed - 0.5)) * 7.5;
                    waveGain[i] = gain * (1.0 - smoothstep(0.37, 1.0, age));
                }
                tint = gl_Color;
            }
        ]],
        fragment = [[
            uniform int surfaceMode;
            uniform vec4 maskWeight;
            uniform vec2 pulseState;
            uniform sampler2D sceneDepth;
            uniform vec2 inverseSize;
            varying vec3 bary, cellLight;
            varying vec3 ray, moment;
            varying float clearance;
            varying float spark;
            varying vec4 waveOffset, waveGain;
            varying vec4 tint;
            void main() {
                if (surfaceMode == 2) {
                    if (gl_FragCoord.z > texture2D(sceneDepth, gl_FragCoord.xy * inverseSize).r) discard;
                    gl_FragDepth = gl_FragCoord.z;
                    gl_FragColor = maskWeight;
                    return;
                }
                // Calculate derivatives before terrain clipping. The ray's
                // squared distance to the center gives a smooth circular rim.
                float edge = 1.0 - dot(moment, moment) / max(dot(ray, ray), 0.00001);
                float width = clamp(0.75 * fwidth(edge), 0.024, 0.09);
                vec3 delta = bary - bary.yzx;
                vec3 footprint = max(fwidth(delta), vec3(0.00001));
                if (surfaceMode == 1 &&
                    gl_FragCoord.z > texture2D(sceneDepth, gl_FragCoord.xy * inverseSize).r) discard;

                // The two largest weights meet on a wall. Recover the winning
                // center's light without interpolating across neighboring cells.
                vec3 pixels = abs(delta) / footprint;
                float distancePx = bary.z <= min(bary.x, bary.y) ? pixels.x
                    : (bary.x <= bary.y ? pixels.y : pixels.z);
                float light = bary.x >= max(bary.y, bary.z) ? cellLight.x / bary.x
                    : (bary.y >= bary.z ? cellLight.y / bary.y : cellLight.z / bary.z);
                float density = max(footprint.x, max(footprint.y, footprint.z));
                float detail = 1.0 - smoothstep(0.16, 0.65, density);
                float seam = 1.0 - smoothstep(0.10, 1.30, distancePx);

                float inside = smoothstep(-0.5 * width, 0.35 * width, edge);
                float glow = 1.0 - smoothstep(0.0, 0.095, abs(edge));
                float core = (1.0 - smoothstep(0.0, width, abs(edge))) * (0.024 / width);
                float rim = max(0.0, 1.0 - abs(edge));
                rim *= rim;
                rim *= rim;
                float selected = tint.a;
                float grid = seam * (0.055 + 0.24 * rim + 0.12 * selected + 0.55 * light);
                float impact = 0.0;
                if (pulseState.y > 0.0) {
                    // Evaluate four crests together. Only the brightest one contributes.
                    vec4 band = max(vec4(0.0), 1.0 - waveOffset * waveOffset);
                    band *= band * waveGain;
                    float ring = max(max(band.x, band.y), max(band.z, band.w));
                    impact = spark * (0.14 + 2.0 * seam * detail)
                        + ring * (0.44 + 0.55 * seam * detail);
                }
                float base = 1.0 - smoothstep(0.0, 0.13, abs(clearance));
                float opacity = (0.008 + 0.25 * rim + detail * (grid + light) + impact
                    + 0.36 * base * base + selected * 0.035) * inside + 0.19 * glow + 0.48 * core;
                opacity = min(1.0, opacity);
                vec3 color = mix(tint.rgb, vec3(0.88, 0.96, 1.0),
                    min(1.0, 0.26 * core + 0.22 * seam * detail + 0.38 * light
                        + 0.10 * selected + 0.45 * impact));
                // Private depth picks the strongest contribution at every visible pixel.
                gl_FragDepth = surfaceMode == 1 ? 1.0 - opacity : gl_FragCoord.z;
                gl_FragColor = vec4(color, opacity);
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
    sphere = gl.GetUniformLocation(shader, "sphere")
    pulseState = gl.GetUniformLocation(shader, "pulseState")
    impactMatrix = gl.GetUniformLocation(shader, "impacts")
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
    surface = gl.CreateTexture(w, h, {format = rgba8, min_filter = GL.NEAREST, mag_filter = GL.NEAREST})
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
    options.phase = (options.unit * 0.618034) % 1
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
    return Spring.IsSphereInView(x, y, z, self.size * 1.055 + 32)
end

function ShieldDome.BeginDraw()
    cameraX, cameraY, cameraZ = Spring.GetCameraPosition()
    drawFrame = Spring.GetGameFrame() + Spring.GetFrameTimeOffset()
end

function ShieldDome:AddImpact(frame, x, y, z, strength)
    if not self.x then return end
    local hits = self.hits
    if not hits then
        hits = {}
        self.hits = hits
    end
    -- Repeated contacts during repulsion should not restart a wave. Under
    -- sustained fire let the oldest ring travel before recycling its slot.
    local slot = (self.lastHitSlot or 0) % maxImpacts + 1
    local hit = hits[slot]
    if hit and frame - hit.frame < 11 then return end
    local dx, dy, dz = x - self.x, y - self.y, z - self.z
    local length = math.sqrt(dx*dx + dy*dy + dz*dz)
    if length < 1 then return end
    dx, dy, dz = dx / length, dy / length, dz / length
    for i = 1, #hits do
        local other = hits[i]
        if frame - other.frame < 4 and dx*other.x + dy*other.y + dz*other.z > 0.99 then return end
    end
    hit = hit or {}
    hit.x, hit.y, hit.z = dx, dy, dz
    hit.frame, hit.strength = frame, strength
    hits[slot], self.lastHitSlot = hit, slot
end

function ShieldDome:Draw()
    local enabled, power = Spring.GetUnitShieldState(self.unit, self.shieldWeaponNum)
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
    gl.Uniform(sphere, x, y, z, r)
    gl.CallList(mesh)
end

local function drawBody(fx)
    local phase = (drawFrame / 165 + fx.phase) % 1
    local hits, count = fx.hits, 0
    if hits and drawFrame - hits[fx.lastHitSlot].frame < rippleFrames then
        for i = 1, #hits do
            local hit = hits[i]
            local age = (drawFrame - hit.frame) / rippleFrames
            if age < 1 then
                local s, j = hit.strength, count * 4
                impactData[j+1], impactData[j+2] = hit.x*s, hit.y*s
                impactData[j+3], impactData[j+4] = hit.z*s, math.max(0, age)
                count = count + 1
            end
        end
        -- One upload per hit shield. The shader ignores unused columns.
        gl.UniformMatrix(impactMatrix, unpack(impactData))
    end
    gl.Uniform(pulseState, phase, count)
    gl.Color(fx.red, fx.green, fx.blue, fx.selected and 1 or 0)
    drawMesh(fx)
end

local function drawBodies(mode)
    gl.UseShader(shader)
    gl.UniformInt(resolveMode, mode)
    if mode == 1 then gl.Uniform(inverseSize, 1/targetWidth, 1/targetHeight) end
    gl.Texture(1, "$heightmap")
    for i = 1, #bodies do drawBody(bodies[i]) end
    gl.Texture(1, false)
    gl.UseShader(0)
    gl.Culling(false)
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
    drawBodies(1)
    gl.RawBindFBO(nil, drawFramebuffer, previous)
    gl.Viewport(x, y, w, h)

    gl.DepthMask(false)
    gl.DepthTest(false)
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
    -- Keep large fields of overlapping rims from hiding units.
    local opacity = math.max(0.52, 1 - math.max(0, #bodies - 4) * 0.025)
    gl.Color(1, 1, 1, opacity)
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
-- another selection. Each RGBA8 channel stores eight bits.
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
            local bit = 2 ^ (index % 8) / 255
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
    if #bodies == 0 and #ranges == 0 then return end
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
        if #bodies > 1 and buffer then
            drawMergedBodies(x, y, w, h)
        else
            drawBodies(0)
        end
        for i = #bodies, 1, -1 do bodies[i] = nil end
    end
    if #ranges > 0 then
        if buffer then drawContours(x, y, w, h) end
        for i = #ranges, 1, -1 do ranges[i] = nil end
    end
    gl.PopAttrib()
    gl.Color(1, 1, 1, 1)
end

return ShieldDome
