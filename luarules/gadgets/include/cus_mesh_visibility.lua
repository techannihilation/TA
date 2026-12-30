-- Large, opaque instanced meshes only. Reuse an ordered subset of triangle
-- indices across nearby views while pieces remain stationary. The regular
-- material still handles animation, lighting, team colors and selection.
local visibility = {}
-- A depth capture and additional draw calls only pay off for dense scenes.
-- Each workgroup handles one block of units. Limit GPU memory for the
-- index lists to 24 MiB and pose snapshots to 8 MiB for the entire view.
local minimumIndices = 3000000
local blockSize = 256
local maxIndices = 6291456
local maxTransforms = 262144
local settleFrames = 6
local zoomInterval = 0.065 -- seconds between extra sweeps during a smooth zoom out
local refreshDistance = 0.085 -- fraction of camera height
local refreshCos = math.cos(math.rad(5))
local cutCos = math.cos(math.rad(10))
local poseRetry = 16
-- Additional subpixel samples for windows without full multisampling.
local extraOffsets = {
	{ 0.125,  0.25}, {-0.25, 0.125}, {0.25, -0.125}, {-0.125, -0.25},
	{ 0.375,  0.375}, {-0.375, -0.375}, {0.375, -0.375}, {-0.375, 0.375},
}
local depthTest = 0x0B71 -- GL_DEPTH_TEST
local blending = 0x0BE2 -- GL_BLEND
local polygonOffset = 0x8037 -- GL_POLYGON_OFFSET_FILL
local alphaToCoverage = 0x809E -- GL_SAMPLE_ALPHA_TO_COVERAGE
local sampleMask = 0x8E51 -- GL_SAMPLE_MASK
local maxVertexBlocks = 0x90D6 -- GL_MAX_VERTEX_SHADER_STORAGE_BLOCKS
local maxBindings = 0x90DD -- GL_MAX_SHADER_STORAGE_BUFFER_BINDINGS
local framebufferBinding = 0x8CA6 -- GL_DRAW_FRAMEBUFFER_BINDING
local viewport = 0x0BA2 -- GL_VIEWPORT
local polygonMode = 0x0B40 -- GL_POLYGON_MODE
local sampleCount = 0x80A9 -- GL_SAMPLES
local depthFunction = 0x0B74 -- GL_DEPTH_FUNC
local depthWrite = 0x0B72 -- GL_DEPTH_WRITEMASK
local captureState = GL.DEPTH_BUFFER_BIT + GL.COLOR_BUFFER_BIT + GL.VIEWPORT_BIT + GL.ENABLE_BIT + GL.POLYGON_BIT
local programs = {}
local posePieces, savePose, countStart, pixelStep
local depthTime, depthOffset, depthStride, markTime, markOffset, markStride, markSize, markStart
local cache, candidate, disabled

-- Recoil uploads two transforms per piece and per model root each simulation
-- frame. Check both endpoints before using a list, without polling every unit
-- from Lua. Recoil derives the previous rotation from the raw matrix and
-- the current rotation from normalized axes. Keep both root rotations so
-- a difference from that decomposition is never mistaken for a new pose.
local poseShader = {
	vertex = [[
		#version 430 core
		layout(location = 6) in uvec4 instData;
		struct Transform { vec4 rot; vec4 posScale; };
		layout(std140, binding = 0) readonly buffer Source { Transform transforms[]; };
		layout(std430, binding = 6) buffer Snapshot { Transform saved[]; };
		uniform int pieces;
		uniform int savePose;
		flat out int emitPoint;
		void main() {
			int base = gl_InstanceID * (pieces + 1);
			bool saving = savePose != 0;
			bool moving = !saving && saved[base].rot.x != 0.0;
			bool changed = false;
			for (int i = 0; i < pieces; ++i) {
				uint offset = instData.x + 2u * uint(i);
				if (offset + 1u >= transforms.length()) {
					changed = true;
					break;
				}
				Transform a = transforms[offset], b = transforms[offset + 1u];
				if (i == 0) {
					// The root has unit scale before matrix decomposition. Save
					// its second quaternion in the spare half of the motion flag.
					if (saving) saved[base].posScale = b.rot;
					bool turning = any(greaterThan(abs(a.rot - b.rot), vec4(0.00002)));
					if (turning || a.posScale.xyz != b.posScale.xyz || a.posScale.w != 1.0 ||
							abs(b.posScale.w - 1.0) > 0.00001 ||
							(!saving && !moving && saved[base].posScale != b.rot)) {
						changed = true;
						break;
					}
					a.posScale.w = b.posScale.w;
				} else if (a.rot != b.rot || a.posScale != b.posScale) {
					changed = true;
					break;
				}
				int index = base + 1 + i;
				if (saving) saved[index] = a;
				else if (!moving && (a.rot != saved[index].rot || a.posScale != saved[index].posScale)) {
					changed = true;
					break;
				}
			}
			// A moving instance keeps all triangles. Check whether it stops
			// so it can rejoin the compact list once it is stationary.
			if (saving) saved[base].rot.x = float(changed);
			emitPoint = int(changed != moving);
		}
	]],
	geometry = [[
		#version 430 core
		layout(points) in;
		layout(points, max_vertices = 1) out;
		flat in int emitPoint[];
		void main() {
			if (emitPoint[0] != 0) {
				gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
				EmitVertex();
				EndPrimitive();
			}
		}
	]],
}

-- Recoil exposes primitive queries but no indirect draw with a custom count.
-- Return the number of triangles through the same asynchronous query used
-- for pose changes. This avoids a buffer download on the render thread.
local countShader = {
	vertex = [[
		#version 430 core
		layout(std430, binding = 7) readonly buffer Scratch { uint data[]; };
		uniform int countStart;
		flat out int emitPoint;
		void main() {
			emitPoint = int(3u * uint(gl_VertexID) < data[countStart]);
		}
	]],
	geometry = poseShader.geometry,
}

local markFragment = [[
	layout(early_fragment_tests) in;
	layout(std430, binding = 7) buffer Scratch { uint data[]; };
	flat in int visibilityInstance;
	uniform int triangleCount;
	uniform int masksStart;
	void main() {
		int triangle = gl_PrimitiveID % triangleCount;
		int word = masksStart + visibilityInstance * ((triangleCount + 31) / 32 + 1) + triangle / 32;
		atomicOr(data[word], 1u << (triangle & 31));
	}
]]

local function compile(params)
	return assert(gl.CreateShader(params), gl.GetShaderLog())
end

local function storage(vectors)
	local buffer = gl.GetVBO(GL.SHADER_STORAGE_BUFFER, true)
	buffer:Define(vectors, {{id = 0, type = GL.UNSIGNED_INT_VEC4, size = 1}})
	return buffer
end

local function releaseBlock(block)
	if block.vao then block.vao:Delete() end
	if block.output then block.output:Delete() end
	if block.scratch then block.scratch:Delete() end
	if block.poses then block.poses:Delete() end
	if block.query then gl.DeleteQuery(block.query) end
end

local function release()
	if not cache then return end
	for _, block in ipairs(cache) do releaseBlock(block) end
	if cache.vertices then cache.vertices:Delete() end
	if cache.instances then cache.instances:Delete() end
	cache = nil
end

function visibility.Reset()
	release()
	for key, shader in pairs(programs) do
		gl.DeleteShader(shader)
		programs[key] = nil
	end
	candidate, disabled = nil, nil
end

local function disable(err)
	visibility.Reset()
	disabled = true
	Spring.Echo("[CUS GL4] Using full meshes after visibility error", err)
end

local function compilePrograms(definitions, vertex)
	local function program(flags, fragment)
		return compile({definitions = definitions .. "\n" .. flags .. "\n", vertex = vertex,
			fragment = fragment or "void main() {}"})
	end
	pixelStep = 1 / 2 ^ gl.GetNumber(0x0D50) -- GL_SUBPIXEL_BITS
	programs.length = compile(countShader)
	countStart = gl.GetUniformLocation(programs.length, "countStart")
	programs.pose = compile(poseShader)
	posePieces = gl.GetUniformLocation(programs.pose, "pieces")
	savePose = gl.GetUniformLocation(programs.pose, "savePose")
	programs.copy = program("#define CUS_COPY_MESH")
	programs.depth = program("#define CUS_CAPTURE")
	programs.mark = program("#define CUS_CAPTURE\n#define CUS_MARK_VISIBLE", markFragment)
	depthTime = gl.GetUniformLocation(programs.depth, "sampleTime")
	depthStride = gl.GetUniformLocation(programs.depth, "poseStride")
	depthOffset = gl.GetUniformLocation(programs.depth, "sampleOffset")
	markTime = gl.GetUniformLocation(programs.mark, "sampleTime")
	markStride = gl.GetUniformLocation(programs.mark, "poseStride")
	markOffset = gl.GetUniformLocation(programs.mark, "sampleOffset")
	markSize = gl.GetUniformLocation(programs.mark, "triangleCount")
	markStart = gl.GetUniformLocation(programs.mark, "masksStart")
	programs.compact = compile({compute = assert(VFS.LoadFile("modelmaterials_gl4/cus_mesh_visibility.comp.glsl"))})
end

function visibility.Initialize(definitions, vertex)
	-- Compile while loading, not on the first frame with a large army.
	if disabled then return false end
	if programs.pose then return true end
	-- The material needs the two engine buffers, normals, vertices and instances.
	if gl.GetNumber(maxVertexBlocks) < 5 or gl.GetNumber(maxBindings) < 8 then
		disabled = true
		return false
	end
	local ok, err = pcall(compilePrograms, definitions, vertex)
	if not ok then disable(err) end
	return ok
end

local function discard(block)
	block.indices, block.validated, block.reading, block.checking, block.rejected = nil, nil, nil, nil, nil
end

local function findBlock(slot)
	return math.floor((slot - 1) / blockSize) + 1
end

function visibility.Invalidate(batch)
	if not cache then return end
	if not batch then
		cache.invalid = true
	elseif batch == cache.batch then
		cache.dirty = true
		-- Slot swaps and appends do not change the poses of other blocks.
		if batch.firstPending then
			for i = findBlock(batch.firstPending), #cache do discard(cache[i]) end
		end
		if batch.moved then
			for _, index in ipairs(batch.moved) do
				local block = cache[findBlock(index)]
				if block then discard(block) end
			end
		end
	end
end

local function drawPose(block)
	block.batch.VAO:DrawArrays(GL.POINTS, 1, 0, block.count, block.first)
end

-- The query counts changing instances, regardless of how many pieces moved.
local function checkPose(block, frame)
	if not block.poses then
		block.poses = storage((block.pieces + 1) * block.count * 2)
		block.query = gl.CreateQuery(GL.PRIMITIVES_GENERATED)
	end
	block.poses:BindBufferRange(6)
	gl.UniformInt(savePose, block.validated and 0 or 1)
	gl.RunQuery(block.query, drawPose, block)
	if not block.validated then gl.MemoryBarrier(GL.SHADER_STORAGE_BARRIER_BIT) end
	block.poses:UnbindBufferRange(6)
	block.checking = frame
end

local function pollPose(block)
	-- Only wait for an existing list on the first draw of a simulation tick.
	-- The query was issued in DrawGenesis, before terrain and model rendering.
	local changed = gl.GetQuery(block.query, block.indices ~= nil)
	if not changed then return end
	-- Each validation point represents one instance. A small moving
	-- minority fits beside the stationary geometry in the same index list.
	local sparse = changed * 16 <= block.count
	if changed == 0 or (not block.validated and sparse) then
		block.validated = block.checking
	else
		discard(block)
		block.delay = sparse and 0 or poseRetry + (block.first / blockSize) % 4
	end
	block.checking = nil
end

local function prepare(block)
	local batch = block.batch
	block.triangles = batch.meshCount / 3
	-- Pack two original 16-bit indices into each word, followed by one
	-- bit per triangle, one clip flag per instance, and the aligned count.
	block.masksStart = math.ceil(batch.meshCount / 2)
	block.countStart = math.ceil((block.masksStart + block.count * (math.ceil(block.triangles / 32) + 1)) / 4) * 4
	block.scratch = storage(block.countStart / 4 + 1)
	local budget = math.min(768, math.floor(maxIndices / batch.maxElements))
	block.capacity = math.ceil(block.count * budget / 64) * 64
	block.output = gl.GetVBO(GL.ELEMENT_ARRAY_BUFFER, true)
	block.output:Define(block.capacity, GL.UNSIGNED_INT)
	block.vao = gl.GetVAO()
	block.vao:AttachIndexBuffer(block.output)
end

local function sample(block, t, dx, dy)
	local batch = block.batch
	local x, y = dx * 2 / cache.width, dy * 2 / cache.height
	gl.DepthMask(true)
	gl.PolygonOffset(false)
	gl.Clear(GL.DEPTH_BUFFER_BIT, 1)
	gl.UseShader(programs.depth)
	gl.Uniform(depthTime, t)
	gl.UniformInt(depthStride, 2 * (block.pieces + 1))
	gl.Uniform(depthOffset, x, y)
	batch.VAO:DrawElements(GL.TRIANGLES, batch.meshCount, 0, block.count, batch.meshBase, block.first)
	gl.DepthMask(false)
	-- Admit nearly coplanar faces. Only the mask pass uses this bias.
	if cache.delay > 0 then
		gl.PolygonOffset(-0.01, -1)
	else
		gl.PolygonOffset(-0.02, -2)
	end
	gl.UseShader(programs.mark)
	gl.Uniform(markTime, t)
	gl.UniformInt(markStride, 2 * (block.pieces + 1))
	gl.Uniform(markOffset, x, y)
	gl.UniformInt(markSize, block.triangles)
	gl.UniformInt(markStart, block.masksStart)
	batch.VAO:DrawElements(GL.TRIANGLES, batch.meshCount, 0, block.count, batch.meshBase, block.first)
	gl.MemoryBarrier(GL.SHADER_STORAGE_BARRIER_BIT)
end

local function markVisible(block)
	-- DrawGenesis runs before the world clears depth. Use the actual window
	-- sample positions. Offscreen MSAA patterns may have a different Y origin.
	gl.Viewport(cache.x, cache.y, cache.width, cache.height)
	gl.DepthTest(GL.LEQUAL)
	gl.ColorMask(false)
	gl.Culling(false)
	gl.Scissor(false)
	gl.StencilTest(false)
	gl.PolygonMode(GL.FRONT_AND_BACK, GL.FILL)
	local batch = block.batch
	if not cache.vertices then
		cache.vertices = storage(batch.vertexCount * 6)
		cache.vertices:BindBufferRange(4)
		gl.UseShader(programs.copy)
		gl.UniformInt(gl.GetUniformLocation(programs.copy, "packedBase"), batch.meshBase)
		batch.VAO:DrawArrays(GL.POINTS, batch.vertexCount, batch.meshBase, 1)
		cache.vertices:UnbindBufferRange(4)
		cache.instances = storage(batch.maxElements)
		cache.dirty = true
	end
	if cache.dirty then
		assert(batch.IBO:CopyTo(cache.instances, batch.numobjects * 16))
		cache.dirty = false
	end
	-- Keep coverage comparable when the window has fewer than eight
	-- samples per pixel. Otherwise a single subpixel pan can expose holes.
	local extra = cache.samples >= 8 and 0 or (cache.samples >= 4 and 1 or #extraOffsets)
	for i = 1, extra do
		local offset = extraOffsets[i]
		sample(block, 0.5, offset[1], offset[2])
	end
	-- A moving view needs only a midpoint capture. Once settled, sample
	-- both endpoints and guard one raster subpixel around the midpoint.
	if cache.delay > 0 then
		sample(block, 0.5, 0, 0)
		return
	end
	sample(block, 0, 0, 0)
	sample(block, 1, 0, 0)
	sample(block, 0.5, -pixelStep, -pixelStep)
	sample(block, 0.5, -pixelStep,  pixelStep)
	sample(block, 0.5,  pixelStep, -pixelStep)
	sample(block, 0.5,  pixelStep,  pixelStep)
end

local function measureLength(block)
	-- One extra primitive distinguishes overflow from an exact fit.
	block.vao:DrawArrays(GL.POINTS, math.floor(block.capacity / 3) + 1)
end

local function capture(block)
	if not block.vao then prepare(block) end
	block.scratch:Clear()
	assert(block.batch.meshIndices:CopyTo(block.scratch, block.batch.meshCount * 2))
	block.scratch:BindBufferRange(7)
	block.poses:BindBufferRange(5)
	gl.PushAttrib(captureState)
	local ok, err = pcall(markVisible, block)
	gl.PopAttrib()
	block.poses:UnbindBufferRange(5)
	assert(ok, err)
	block.output:BindBufferRange(6, 0, nil, GL.SHADER_STORAGE_BUFFER)
	gl.UseShader(programs.compact)
	gl.UniformInt(gl.GetUniformLocation(programs.compact, "triangleCount"), block.triangles)
	gl.UniformInt(gl.GetUniformLocation(programs.compact, "masksStart"), block.masksStart)
	gl.UniformInt(gl.GetUniformLocation(programs.compact, "countStart"), block.countStart)
	gl.UniformInt(gl.GetUniformLocation(programs.compact, "instanceCount"), block.count)
	gl.UniformInt(gl.GetUniformLocation(programs.compact, "first"), block.first)
	gl.DispatchCompute(1, 1, 1, GL.ELEMENT_ARRAY_BARRIER_BIT + GL.SHADER_STORAGE_BARRIER_BIT + GL.BUFFER_UPDATE_BARRIER_BIT)
	gl.UseShader(programs.length)
	gl.UniformInt(countStart, block.countStart)
	gl.RunQuery(block.query, measureLength, block)
	gl.UseShader(0)
	block.output:UnbindBufferRange(6)
	block.scratch:UnbindBufferRange(7)
	block.reading, block.indices, block.view = true, nil, cache.anchor
end

-- Keep occlusion independent between blocks. Moving a single unit only
-- invalidates its block, and at most one block is built per draw frame.
local function resizeBlocks(list)
	local batch = list.batch
	if not list.pieces then
		local pieces = Spring.GetUnitPieceList(batch.objectsArray[1])
		if not pieces then return end
		list.pieces = #pieces + 1
	end
	local n = batch.numobjects
	-- Reserve one extra transform for each instance's motion flag.
	local fits = n * (list.pieces + 1) <= maxTransforms
	local keep = fits and math.min(#list, math.floor(math.min(n, list.count or 0) / blockSize)) or 0
	for i = #list, keep + 1, -1 do
		releaseBlock(list[i])
		list[i] = nil
	end
	list.count = n
	if not fits then return end
	for first = keep * blockSize, n - 1, blockSize do
		list[#list + 1] = {
			batch = batch, first = first, count = math.min(blockSize, n - first),
			pieces = list.pieces, delay = keep > 0 and settleFrames or 0,
		}
	end
end

-- The query alternates between pose validation and the initial index count.
-- A pending or stale result leaves the regular draw in charge of this block.
local function updateBlock(block, frame)
	if block.rejected then
		if block.view == cache.anchor then return false end
		block.rejected = nil
	end
	if block.delay > 0 then
		block.delay = block.delay - 1
		return false
	end
	if block.checking then pollPose(block) end
	if block.checking or block.delay > 0 then return false end
	if block.reading then
		local triangles = gl.GetQuery(block.query, false)
		if not triangles then return false end
		local count = triangles * 3
		block.reading = nil
		if count == 0 or count > block.capacity then
			-- Empty or oversized lists use the original draw until the view changes.
			block.rejected = true
			return false
		end
		block.indices = count
	end
	return block.validated ~= frame or not block.indices or block.view ~= cache.anchor
end

-- A nearby view can reuse the same faces at the cost of slight aliasing
-- during motion. Scale the allowed travel with height above the ground.
local function updateView()
	local matrix = {gl.GetMatrixData("viewprojection")}
	local previous, view = cache.view, cache.anchor
	local moved = not previous
	if previous then
		for i = 1, 16 do
			if matrix[i] ~= previous[i] then
				moved = true
				break
			end
		end
	end
	if moved then
		cache.view, cache.delay = matrix, previous and settleFrames or 0
	else
		if cache.delay == 0 then return end
		-- SmoothCam can pause for a few frames between subpixel steps.
		-- Let those steps finish before repeating the expensive settled pass.
		if cache.delay == 1 and cache.zoomTail
				and Spring.DiffTimers(Spring.GetTimer(), cache.zoomTail) < zoomInterval then return end
		cache.delay = cache.delay - 1
		if cache.delay > 0 then return end
		-- Request accurate masks on coming to rest, even after a tiny pan.
	end
	local x, y, z = Spring.GetCameraPosition()
	local dx, dy, dz = Spring.GetCameraDirection()
	local fov = Spring.GetCameraFOV()
	local zoomOut = view and (y > cache.lastY or fov > cache.lastFov)
	cache.lastY, cache.lastFov, cache.zoomTail = y, fov, nil
	if moved and view then
		local a, b, c = x - view.x, y - view.y, z - view.z
		local distanceSq = a*a + b*b + c*c
		local direction = dx*view.dx + dy*view.dy + dz*view.dz
		local zoom = math.abs(fov - view.fov)
		if distanceSq < view.limitSq and direction >= refreshCos and zoom < 2 then
			if not zoomOut then return end
			-- A smooth zoom can stay inside the travel threshold for over a
			-- second. Keep refreshing the shrinking silhouettes during that tail.
			local now = Spring.GetTimer()
			view.zoomStart = view.zoomStart or now
			-- Ignore drift of roughly a hundredth of a pixel at a 500 px radius.
			if math.abs(b) < view.height * 0.00002 and zoom < 0.001 then
				cache.zoomTail = now
				return
			end
			-- Finish the current sweep before starting another. Restarting early
			-- would keep refreshing the same blocks at the front of the batch.
			if not view.ready or Spring.DiffTimers(now, view.zoomStart) < zoomInterval then return end
		else
			-- A cut drops all old lists. A normal pan may keep the immediately
			-- preceding view while refreshing one block at a time.
			local cut = distanceSq > view.limitSq * 4 or direction < cutCos or zoom >= 5
			for _, block in ipairs(cache) do
				if cut or block.view ~= view then discard(block) end
			end
		end
	end
	local height = math.max(64, y - Spring.GetGroundHeight(x, z))
	local limit = height * refreshDistance
	cache.anchor = {
		x = x, y = y, z = z, dx = dx, dy = dy, dz = dz,
		fov = fov, height = height, limitSq = limit * limit,
	}
end

local function update()
	local batch = candidate
	candidate = nil
	if cache and (not batch or cache.invalid or cache.batch ~= batch or cache.ibo ~= batch.IBO) then release() end
	if not batch then return end
	if not cache then cache = {batch = batch, ibo = batch.IBO} end
	updateView()
	-- Queued changes reach the instance buffer later in DrawWorldPreUnit.
	if batch.queued then return end
	if batch.numobjects ~= cache.count then resizeBlocks(cache) end
	if not cache[1] or not cache.width then return end
	local frame = Spring.GetGameFrame()
	local pending, checking
	for _, block in ipairs(cache) do
		if updateBlock(block, frame) then
			if block.validated ~= frame then
				if not checking then
					gl.UseShader(programs.pose)
					gl.UniformInt(posePieces, block.pieces)
					checking = true
				end
				checkPose(block, frame)
			elseif not pending or (pending.indices and not block.indices) then
				pending = block
			end
		end
	end
	if checking then gl.UseShader(0) end
	if not checking and not pending then cache.anchor.ready = true end
	-- Blocks not yet visited retain their previous list during the refresh.
	if pending and gl.GetNumber(framebufferBinding) == 0 then capture(pending) end
end

function visibility.Update()
	if not candidate and not cache then return end
	local ok, err = pcall(update)
	if not ok then
		gl.UseShader(0)
		disable(err)
	end
end

function visibility.Draw(batch, shader, uniformBinID, usePackedMesh)
	local n = batch.numobjects
	if not shader.packed or disabled or batch.meshOffset ~= 0
			or n < blockSize or n > 32768 or n * batch.meshCount < minimumIndices then
		return false
	end
	if not candidate or n * batch.meshCount > candidate.numobjects * candidate.meshCount then candidate = batch end
	if not cache or cache.invalid or cache.batch ~= batch or cache.ibo ~= batch.IBO
			or cache.count ~= n then return false end
	-- An offscreen pass may use a different viewport or MSAA pattern.
	if gl.GetNumber(framebufferBinding) ~= 0 or gl.GetNumber(depthFunction) ~= GL.LEQUAL
			or gl.GetNumber(depthWrite) ~= 1 or gl.GetNumber(depthTest) ~= 1
			or gl.GetNumber(blending) ~= 0 or gl.GetNumber(polygonOffset) ~= 0
			or gl.GetNumber(alphaToCoverage) ~= 0 or gl.GetNumber(sampleMask) ~= 0 then return false end
	local front, back = gl.GetNumber(polygonMode, 2)
	if front ~= GL.FILL or back ~= GL.FILL then return false end
	local samples = gl.GetNumber(sampleCount)
	local x, y, w, h = gl.GetNumber(viewport, 4)
	if not cache.width then
		cache.samples = samples
		cache.x, cache.y, cache.width, cache.height = x, y, w, h
		return false
	end
	if x ~= cache.x or y ~= cache.y or w ~= cache.width or h ~= cache.height or samples ~= cache.samples then
		cache.invalid = true
		return false
	end
	if not cache[1] or not cache.instances then return false end
	local frame = Spring.GetGameFrame()
	local packed = shader.packed
	local stride, base = batch.meshCount, batch.meshBase
	local drawing, initialized, start = false, false, 0
	cache.instances:BindBufferRange(5)
	cache.vertices:BindBufferRange(4)
	for _, block in ipairs(cache) do
		if block.checking and block.indices then pollPose(block) end
		if block.validated == frame and block.indices then
			-- Merge adjacent dynamic blocks into a normal instanced draw.
			if block.first > start then
				if drawing then gl.UseShader(shader.shaderObj) end
				batch.VAO:DrawElements(GL.TRIANGLES, stride, 0, block.first - start, base, start)
				drawing = false
			end
			if not initialized then
				usePackedMesh(packed, batch, uniformBinID)
				initialized = true
			elseif not drawing then
				gl.UseShader(packed.shaderObj)
			end
			drawing = true
			block.vao:DrawElements(GL.TRIANGLES, block.indices)
			start = block.first + block.count
		end
	end
	cache.instances:UnbindBufferRange(5)
	cache.vertices:UnbindBufferRange(4)
	if not drawing then return false end
	gl.UseShader(shader.shaderObj)
	if start < n then batch.VAO:DrawElements(GL.TRIANGLES, stride, 0, n - start, base, start) end
	return true
end

return visibility
