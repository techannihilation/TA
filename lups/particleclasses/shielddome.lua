-- Visual inspiration: Flow Shield by Christian Oritz
-- https://pmnd.rs/blog/creating-flow-shield/
-- Independent GLSL implementation for Tech Annihilation.

local ShieldDome = {}
ShieldDome.__index = ShieldDome

local mesh, shader, surfaceParams
local vao, instances, indexBuffer, indexCount
local capacity, instanceData = 0, {}
local instanceLayout = {
    {id = 1, name = "sphere", size = 4},
    {id = 2, name = "tintPhase", size = 4},
    {id = 3, name = "hit0", size = 4},
    {id = 4, name = "hit1", size = 4},
    {id = 5, name = "hit2", size = 4},
    {id = 6, name = "hit3", size = 4},
}
local stride = #instanceLayout * 4
local buffer, surface, priorityDepth, sceneDepth
local targetWidth, targetHeight
local bodies = {}
local drawFramebuffer = 0x8CA9 -- GL_DRAW_FRAMEBUFFER
local viewport = 0x0BA2 -- GL_VIEWPORT
local rgba8 = 0x8058 -- GL_RGBA8
local depth24 = 0x81A6 -- GL_DEPTH_COMPONENT24
local cameraX, cameraY, cameraZ, gameFrame, drawFrame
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
    local vertices, indices = {}, {}
    for _, face in ipairs(faces) do
        local a, b, c = points[face[1]], points[face[2]], points[face[3]]
        local faceVertices = {}
        local function vertex(i, j)
            local key = i * (steps + 1) + j
            if faceVertices[key] then return faceVertices[key] end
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
                + math.floor(z*1024+0.5)*307) % 997
            -- Every triangle has all three (i-j) residues. Store the barycentric
            -- channel with the seed so adjacent triangles can share vertices.
            local k = #vertices
            vertices[k+1], vertices[k+2], vertices[k+3], vertices[k+4] = x, y, z, seed * 3 + (i-j) % 3
            faceVertices[key] = k / 4
            return k / 4
        end
        local function triangle(i0, j0, i1, j1, i2, j2)
            local k = #indices
            indices[k+1], indices[k+2], indices[k+3] = vertex(i0, j0), vertex(i1, j1), vertex(i2, j2)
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
    mesh = assert(gl.GetVBO(GL.ARRAY_BUFFER, false))
    mesh:Define(#vertices / 4, {{id = 0, name = "normalSeed", size = 4}})
    mesh:Upload(vertices)
    indexCount = #indices
    indexBuffer = assert(gl.GetVBO(GL.ELEMENT_ARRAY_BUFFER, false))
    indexBuffer:Define(indexCount, GL.UNSIGNED_INT)
    indexBuffer:Upload(indices)
end

function ShieldDome.Initialize()
    shader = gl.CreateShader({
        uniformInt = {heightMap = 1},
        uniform = {heightScale = {1/(Game.mapSizeX + 8), 1/(Game.mapSizeZ + 8)}},
        vertex = [[#version 430 compatibility
            layout(location = 0) in vec4 normalSeed;
            layout(location = 1) in vec4 sphere;
            layout(location = 2) in vec4 tintPhase;
            layout(location = 3) in mat4 impacts;
            uniform sampler2D heightMap;
            uniform vec2 heightScale;
            out vec3 bary, cellLight;
            out vec3 ray, moment;
            out float clearance, spark;
            out vec4 waveOffset;
            flat out vec4 waveGain;
            flat out vec3 tint;
            void main() {
                vec3 n = normalSeed.xyz;
                vec3 camera = (gl_ModelViewMatrixInverse[3].xyz - sphere.xyz) / sphere.w;
                vec3 view = camera - n;
                float facing = dot(n, normalize(view));
                // Leave room for a soft halo only near the silhouette.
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
                int seedChannel = int(normalSeed.w);
                float seed = float(seedChannel / 3) / 997.0;
                float phase = tintPhase.w;
                float beat = fract(phase * (5.0 + floor(seed * 6.0)) + seed);
                float pulse = 1.0 - smoothstep(0.04, 0.23, abs(beat - 0.5));
                bary = vec3(0.0);
                bary[seedChannel % 3] = 1.0;
                cellLight = bary * (0.025 * pulse);

                // Interpolate signed chord distances, so a narrow crest can
                // travel smoothly between mesh vertices without trigonometry.
                spark = 0.0;
                waveOffset = vec4(0.0);
                waveGain = vec4(0.0);
                for (int i = 0; i < 4; ++i) {
                    vec4 hit = impacts[i];
                    if (hit.w < 0.0) break;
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
                tint = tintPhase.rgb;
            }
        ]],
        fragment = [[#version 430 compatibility
            // Scene depth UV scale and colour resolution (zero for direct drawing).
            uniform vec3 surfaceParams;
            uniform sampler2D sceneDepth;
            in vec3 bary, cellLight;
            in vec3 ray, moment;
            in float clearance, spark;
            in vec4 waveOffset;
            flat in vec4 waveGain;
            flat in vec3 tint;
            void main() {
                // Calculate derivatives before terrain clipping. The ray's
                // squared distance to the center gives a smooth circular rim.
                float edge = 1.0 - dot(moment, moment) / max(dot(ray, ray), 0.00001);
                bool merged = surfaceParams.z > 0.0;
                float scale = merged ? surfaceParams.z : 1.0;
                float width = clamp(0.75 * scale * fwidth(edge), 0.024, 0.09);
                vec3 delta = bary - bary.yzx;
                vec3 footprint = max(scale * fwidth(delta), vec3(0.00001));
                if (merged &&
                    gl_FragCoord.z > texture2D(sceneDepth, gl_FragCoord.xy * surfaceParams.xy).r) discard;

                // The two largest weights meet on a wall. Recover the winning
                // center's light without interpolating across neighboring cells.
                vec2 wall = bary.z <= min(bary.x, bary.y) ? vec2(delta.x, footprint.x)
                    : (bary.x <= bary.y ? vec2(delta.y, footprint.y) : vec2(delta.z, footprint.z));
                float distancePx = abs(wall.x) / wall.y;
                float weight = max(bary.x, max(bary.y, bary.z));
                float light = (bary.x == weight ? cellLight.x
                    : (bary.y == weight ? cellLight.y : cellLight.z)) / weight;
                float density = max(footprint.x, max(footprint.y, footprint.z));
                float detail = 1.0 - smoothstep(0.16, 0.65, density);
                float seam = 1.0 - smoothstep(0.10, 1.30, distancePx);

                float inside = smoothstep(-0.5 * width, 0.35 * width, edge);
                float glow = 1.0 - smoothstep(0.0, 0.095, abs(edge));
                float core = (1.0 - smoothstep(0.0, width, abs(edge))) * (0.024 / width);
                float rim = max(0.0, 1.0 - abs(edge));
                rim *= rim;
                rim *= rim;
                float grid = seam * (0.055 + 0.24 * rim + 0.55 * light);
                float impact = 0.0;
                if (waveGain.x > 0.0) {
                    // Evaluate four crests together. Only the brightest one contributes.
                    vec4 band = max(vec4(0.0), 1.0 - waveOffset * waveOffset);
                    band *= band * waveGain;
                    float ring = max(max(band.x, band.y), max(band.z, band.w));
                    impact = spark * (0.14 + 2.0 * seam * detail)
                        + ring * (0.44 + 0.55 * seam * detail);
                }
                float base = 1.0 - smoothstep(0.0, 0.13, abs(clearance));
                float opacity = (0.008 + 0.25 * rim + detail * (grid + light) + impact
                    + 0.36 * base * base) * inside + 0.19 * glow + 0.48 * core;
                opacity = min(1.0, opacity);
                vec3 color = mix(tint, vec3(0.88, 0.96, 1.0),
                    min(1.0, 0.26 * core + 0.22 * seam * detail + 0.38 * light + 0.45 * impact));
                // Private depth picks the strongest contribution at every visible pixel.
                gl_FragDepth = merged ? 1.0 - opacity : gl_FragCoord.z;
                // Filter premultiplied colours when upscaling translucent rims.
                gl_FragColor = vec4(scale < 1.0 ? color * opacity : color, opacity);
            }
        ]],
    })
    if not shader then
        Spring.Echo("ShieldDome shader: " .. gl.GetShaderLog())
        return false
    end
    surfaceParams = gl.GetUniformLocation(shader, "surfaceParams")
    buildMesh()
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
    surface = gl.CreateTexture(w, h, {format = rgba8, min_filter = GL.NEAREST, mag_filter = GL.LINEAR})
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
    if vao then vao:Delete() end
    if instances then instances:Delete() end
    if mesh then mesh:Delete() end
    if indexBuffer then indexBuffer:Delete() end
    vao, instances, mesh, indexBuffer, capacity = nil, nil, nil, nil, 0
    if shader then gl.DeleteShader(shader) end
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
    gameFrame = Spring.GetGameFrame()
    drawFrame = gameFrame + Spring.GetFrameTimeOffset()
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

local function updateCharge(self)
    self.chargeFrame = gameFrame
    local enabled, power = Spring.GetUnitShieldState(self.unit, self.shieldWeaponNum)
    self.active = enabled and enabled ~= 0
    if not self.active then return end

    local charge = 1
    if self.shieldCapacity > 0 then
        charge = math.min(1, math.max(0, power / self.shieldCapacity))
    end
    local full, empty = self.colormap1[1], self.colormap1[2]
    self.red = empty[1] + charge * (full[1] - empty[1])
    self.green = empty[2] + charge * (full[2] - empty[2])
    self.blue = empty[3] + charge * (full[3] - empty[3])
end

function ShieldDome:Draw()
    if self.chargeFrame ~= gameFrame then updateCharge(self) end
    if self.active then bodies[#bodies + 1] = self end
end

local function reserveInstances(count)
    if count <= capacity then return end
    if vao then vao:Delete() end
    if instances then instances:Delete() end
    capacity = math.max(16, count, capacity * 2)
    instances = assert(gl.GetVBO(GL.ARRAY_BUFFER, true))
    instances:Define(capacity, instanceLayout)
    vao = assert(gl.GetVAO())
    vao:AttachVertexBuffer(mesh)
    vao:AttachIndexBuffer(indexBuffer)
    vao:AttachInstanceBuffer(instances)
    -- Keep a dense upload array, even when only a few shields have waves.
    for i = #instanceData + 1, capacity * stride do instanceData[i] = 0 end
end

local function writeInstance(fx, offset)
    local data = instanceData
    data[offset+1], data[offset+2], data[offset+3], data[offset+4] = fx.x, fx.y, fx.z, fx.size
    data[offset+5], data[offset+6], data[offset+7] = fx.red, fx.green, fx.blue
    data[offset+8] = (drawFrame / 165 + fx.phase) % 1

    local hits, j = fx.hits, offset + 8
    if hits and drawFrame - hits[fx.lastHitSlot].frame < rippleFrames then
        for i = 1, #hits do
            local hit = hits[i]
            local age = (drawFrame - hit.frame) / rippleFrames
            if age < 1 then
                local s = hit.strength
                data[j+1], data[j+2], data[j+3] = hit.x*s, hit.y*s, hit.z*s
                data[j+4] = math.max(0, age)
                j = j + 4
            end
        end
    end
    -- A negative age ends the active columns, including after slot reuse.
    if j < offset + stride then data[j+4] = -1 end
end

local function drawBodies(scale, sx, sy)
    local count = #bodies
    reserveInstances(count)
    -- Pack outside and inside views from opposite ends of one buffer.
    local outside, inside = 0, 0
    for i = 1, count do
        local fx = bodies[i]
        local dx, dy, dz = cameraX - fx.x, cameraY - fx.y, cameraZ - fx.z
        if dx*dx + dy*dy + dz*dz < fx.size*fx.size then
            inside = inside + 1
            writeInstance(fx, (count - inside) * stride)
        else
            writeInstance(fx, outside * stride)
            outside = outside + 1
        end
    end
    instances:Upload(instanceData, -1, 0, 1, count * stride)
    gl.UseShader(shader)
    gl.Uniform(surfaceParams, sx or 0, sy or 0, scale)
    gl.Texture(1, "$heightmap")
    if outside > 0 then
        gl.Culling(GL.BACK)
        vao:DrawElements(GL.TRIANGLES, indexCount, 0, outside)
    end
    if inside > 0 then
        gl.Culling(GL.FRONT)
        vao:DrawElements(GL.TRIANGLES, indexCount, 0, inside, 0, outside)
    end
    gl.Texture(1, false)
    gl.UseShader(0)
    gl.Culling(false)
end

-- Only copy depth and composite pixels covered by the domes. Bound the
-- projected spheres including the skirt, and allow for bilinear filtering.
local function shieldBounds(w, h)
    local ax, ay, _, aw, bx, by, _, bw, cx, cy, _, cw, dx, dy, _, dw = gl.GetMatrixData("viewprojection")
    local xx, yy = ax*ax + bx*bx + cx*cx, ay*ay + by*by + cy*cy
    local xw, yw = ax*aw + bx*bw + cx*cw, ay*aw + by*bw + cy*cw
    local ww = aw*aw + bw*bw + cw*cw
    local left, bottom, right, top = 1, 1, -1, -1
    local coverage = 0
    for i = 1, #bodies do
        local fx = bodies[i]
        local x, y, z, r = fx.x, fx.y, fx.z, fx.size * 1.055
        local depth = aw*x + bw*y + cw*z + dw
        local rr = r*r
        local denom = depth*depth - ww*rr
        if depth <= 0 or denom <= 0 then return 0, 0, w, h, 0 end
        -- Solve for the two tangent planes on each axis. Simple nearest-depth
        -- bounds can include most of the viewport around a large off-axis dome.
        local px, py = ax*x + bx*y + cx*z + dx, ay*x + by*y + cy*z + dy
        local inv = 1 / denom
        local u, v = (px*depth - xw*rr)*inv, (py*depth - yw*rr)*inv
        local du = math.sqrt(math.max(0, u*u - (px*px - xx*rr)*inv))
        local dv = math.sqrt(math.max(0, v*v - (py*py - yy*rr)*inv))
        local l, b, rgt, t = math.max(-1, u-du), math.max(-1, v-dv), math.min(1, u+du), math.min(1, v+dv)
        if rgt > l and t > b then
            left, right = math.min(left, l), math.max(right, rgt)
            bottom, top = math.min(bottom, b), math.max(top, t)
            coverage = coverage + (rgt-l)*(t-b)
        end
    end
    return math.max(0, math.floor((left+1)*w*0.5)-3), math.max(0, math.floor((bottom+1)*h*0.5)-3),
        math.min(w, math.ceil((right+1)*w*0.5)+3), math.min(h, math.ceil((top+1)*h*0.5)+3),
        coverage * (math.pi / 16) -- Estimated projected disk area in screens.
end

local function drawMergedBodies(x, y, w, h)
    local l, b, r, t, coverage = shieldBounds(w, h)
    if r <= l or t <= b then return end
    gl.CopyToTexture(sceneDepth, l, b, x+l, y+b, r-l, t-b)
    gl.Texture(0, false)
    -- Bound fragment work for dense distant fields. Keep native scene depth
    -- and the same cell layout, impact waves and screen-space seam widths.
    local scale = 1
    if #bodies >= 12 and coverage > 0 then
        local _, _, _, ground = Spring.GetGroundExtremes()
        if cameraY - math.max(ground, 0) > 2048 then
            local basic = GG.Lups.GetQuality() == 1
            if coverage >= 1 then
                scale = basic and 0.5 or 2/3
            elseif coverage >= 0.5 or (basic and #bodies >= 24) then
                scale = 0.75
            end
        end
    end
    local reduced = scale < 1
    local sw, sh = math.max(1, math.floor(w * scale)), math.max(1, math.floor(h * scale))
    local previous = gl.RawBindFBO(buffer, drawFramebuffer)
    gl.Viewport(0, 0, sw, sh)
    gl.Blending(false)
    gl.DepthTest(GL.LESS)
    gl.DepthMask(true)
    gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 0)
    gl.Clear(GL.DEPTH_BUFFER_BIT, 1)
    gl.Texture(0, sceneDepth)
    drawBodies(scale, w/(sw*targetWidth), h/(sh*targetHeight))
    gl.RawBindFBO(nil, drawFramebuffer, previous)
    gl.Viewport(x, y, w, h)

    gl.DepthMask(false)
    gl.DepthTest(false)
    gl.Blending(reduced and GL.ONE or GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
    -- Keep large fields of overlapping rims from hiding units.
    local opacity = math.max(0.52, 1 - math.max(0, #bodies - 4) * 0.025)
    local rgb = reduced and opacity or 1
    gl.Color(rgb, rgb, rgb, opacity)
    gl.Texture(0, surface)
    gl.MatrixMode(GL.PROJECTION)
    gl.PushMatrix()
    gl.LoadIdentity()
    gl.MatrixMode(GL.MODELVIEW)
    gl.PushMatrix()
    gl.LoadIdentity()
    local u, v = sw/(w*targetWidth), sh/(h*targetHeight)
    gl.TexRect(2*l/w-1, 2*b/h-1, 2*r/w-1, 2*t/h-1, l*u, b*v, r*u, t*v)
    gl.PopMatrix()
    gl.MatrixMode(GL.PROJECTION)
    gl.PopMatrix()
    gl.MatrixMode(GL.MODELVIEW)
    gl.Texture(0, false)
    gl.DepthTest(GL.LEQUAL)
end

function ShieldDome.EndDraw()
    if #bodies == 0 then return end
    gl.PushAttrib(GL.COLOR_BUFFER_BIT + GL.DEPTH_BUFFER_BIT + GL.POLYGON_BIT)
    gl.Texture(false)
    gl.DepthMask(false)
    if #bodies > 1 then
        local x, y, w, h = gl.GetNumber(viewport, 4)
        if prepareBuffer(w, h) then
            drawMergedBodies(x, y, w, h)
        else
            drawBodies(0)
        end
    else
        drawBodies(0)
    end
    for i = #bodies, 1, -1 do bodies[i] = nil end
    gl.PopAttrib()
    gl.Color(1, 1, 1, 1)
end

-- World-space domes need no per-particle matrix stack changes.
local noGroups = {}
function ShieldDome.DrawBatch(groups)
    local effects = groups[-1]
    if effects and effects.visible then
        ShieldDome.BeginDraw()
        for i = 1, #effects do
            local fx = effects[i]
            if fx.visible then fx:Draw() end
        end
        ShieldDome.EndDraw()
    end
    return noGroups
end

return ShieldDome
