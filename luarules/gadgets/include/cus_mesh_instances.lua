-- Large groups of one opaque model can use a single instanced draw. Recoil
-- exposes the shared vertex VBO but not each model's index range. Capture
-- one copy of the exact triangle indices, without rasterizing or duplicating
-- vertices. All animations and per-unit uniforms still come from Recoil.
local meshes = {}
local minimumInstances = 128
local scratchSize = 16384 -- uvec4s including one header
local counts, queued = {}, {}
local shader, captureVAO, scratch, current

local function initialize(vertices, indices)
	shader = gl.CreateShader({
		vertex = [[
			#version 430 core
			flat out uint vertexIndex;
			void main() {
				vertexIndex = uint(gl_VertexID);
			}
		]],
		geometry = [[
			#version 430 core
			layout(triangles) in;
			layout(points, max_vertices = 1) out;
			flat in uint vertexIndex[];
			layout(std430, binding = 6) buffer Mesh {
				uint count;
				uint written;
				uvec2 padding;
				uint indices[];
			};
			void main() {
				uint start = uint(gl_PrimitiveIDIn) * 3u;
				atomicMax(count, start + 3u);
				if (start + 3u > uint(indices.length())) return;
				indices[start] = vertexIndex[0];
				indices[start + 1u] = vertexIndex[1];
				indices[start + 2u] = vertexIndex[2];
				atomicAdd(written, 3u);
			}
		]],
	})
	assert(shader, gl.GetShaderLog())
	captureVAO = gl.GetVAO()
	captureVAO:AttachVertexBuffer(vertices)
	captureVAO:AttachIndexBuffer(indices)
	scratch = gl.GetVBO(GL.SHADER_STORAGE_BUFFER, true)
	scratch:Define(scratchSize, {{id = 0, type = GL.UNSIGNED_INT_VEC4, size = 1}})
end

local function capture(defID)
	captureVAO:ClearSubmission()
	captureVAO:AddUnitDefsToSubmission(defID)
	scratch:Upload({0, 0, 0, 0})
	scratch:BindBufferRange(6)
	gl.UseShader(shader)
	local ok, err = pcall(captureVAO.Submit, captureVAO)
	gl.UseShader(0)
	scratch:UnbindBufferRange(6)
	assert(ok, err)
	gl.MemoryBarrier(GL.BUFFER_UPDATE_BARRIER_BIT)
end

local function makeVAO(vertices, indices, ibo)
	local vao = gl.GetVAO()
	vao:AttachVertexBuffer(vertices)
	vao:AttachIndexBuffer(indices)
	vao:AttachInstanceBuffer(ibo)
	return vao
end

local function makeBatch(ids, textures, flush, mesh, count)
	local positions = {}
	for i = 1, #ids do positions[ids[i]] = i end
	local batch = {
		textures = textures, maxElements = 0, firstPending = 1,
		numobjects = #ids, objectsArray = ids, objectsIndex = positions,
		meshIndices = mesh, meshCount = count,
	}
	flush(batch)
	return batch
end

-- Estimate post-transform cache work once per promoted mesh. Avoid
-- reordering strips and already-local triangle lists that do not benefit.
local function cacheMisses(indices, count)
	local stamps, misses = {}, 0
	for i = 1, count do
		local id = indices[i]
		if not stamps[id] or misses - stamps[id] >= 32 then
			misses = misses + 1
			stamps[id] = misses
		end
	end
	return misses
end

-- Some S3O exporters write the first triangle of every quad, then all
-- second triangles. Restore adjacent pairs in the opaque mesh so the GPU
-- can reuse both vertices of each diagonal. Preserve every triangle and
-- its winding. Bound the one-time Lua work when promoting a large mesh.
local function compactIndices(mesh, count)
	if count > 12288 then return end
	local src = scratch:Download(-1, 1, math.ceil(count / 4), true)
	local base, last = src[1], src[1]
	local pending, partner = {}, {}
	for i = 1, count, 3 do
		local a, b, c = src[i], src[i+1], src[i+2]
		base, last = math.min(base, a, b, c), math.max(last, a, b, c)
		local j = pending[a]
		if j and (src[j+1] == c or src[j+2] == b) then
			partner[j], partner[i], pending[a] = i, false, nil
		else
			pending[a] = i
		end
	end
	-- Recoil uses float Lua numbers and reserves 0xffff for primitive restart.
	if last >= 16777216 or last - base >= 65535 then return end
	local dst, n = {}, 0
	for i = 1, count, 3 do
		local j = partner[i]
		if j ~= false then
			dst[n+1], dst[n+2], dst[n+3] = src[i]-base, src[i+1]-base, src[i+2]-base
			n = n + 3
			if j then
				dst[n+1], dst[n+2], dst[n+3] = src[j]-base, src[j+1]-base, src[j+2]-base
				n = n + 3
			end
		end
	end
	if cacheMisses(dst, n) >= cacheMisses(src, count) then
		for i = 1, count do dst[i] = src[i] - base end
	end
	mesh:Define(count, GL.UNSIGNED_SHORT)
	mesh:Upload(dst)
	return base, last - base + 1
end

local function promote(job, vertices, definitions, flush, debugmode)
	-- Read the header several frames after submission. A model
	-- too large for the scratch buffer stays in the ordinary multi-draw.
	local header = scratch:Download(-1, 0, 1, true)
	local count = header[1]
	if count == 0 or count ~= header[2] or count > (scratchSize - 1) * 4 then return end
	local batch = job.materials[job.key]
	if not batch or batch.numobjects < minimumInstances then return end
	local mesh = gl.GetVBO(GL.ELEMENT_ARRAY_BUFFER, false)
	local base, vertexCount = compactIndices(mesh, count)
	if not base then
		mesh:Define(count + 4, GL.UNSIGNED_INT)
		if not scratch:CopyTo(mesh, (count + 4) * 4) then return end
	end
	-- A homogeneous batch only needs a new VAO. Retain the instance
	-- buffer and both ID maps, even for an entire army of one type.
	local dedicated, remaining = batch, nil
	local ids = batch.objectsArray
	for i = 1, batch.numobjects do
		if definitions[ids[i]] ~= job.defID then
			local selected, rest = {}, {}
			for j = 1, batch.numobjects do
				local id = ids[j]
				local target = definitions[id] == job.defID and selected or rest
				target[#target + 1] = id
			end
			if #selected < minimumInstances then return end
			-- Publish both replacements together so a failed allocation
			-- leaves all units sharing the atlas in their original batch.
			dedicated = makeBatch(selected, batch.textures, flush, mesh, count)
			remaining = makeBatch(rest, batch.textures, flush)
			break
		end
	end
	if dedicated == batch then
		batch.VAO = makeVAO(vertices, mesh, batch.IBO)
		batch.meshIndices, batch.meshCount = mesh, count
	end
	dedicated.vertexCount = vertexCount
	dedicated.meshOffset, dedicated.meshBase = base and 0 or 4, base or 0
	job.materials[-job.defID] = dedicated
	job.materials[job.key] = remaining
	if debugmode then
		Spring.Echo("[CUS GL4] Instanced", job.defID, dedicated.numobjects, count, remaining and remaining.numobjects or 0)
	end
end

-- Construction and finished instances of the same model use separate
-- draws. Negative group IDs count nanoframes, but capture uses the real ID.
function meshes.Add(materials, key, groupID)
	if shader == false then return end
	local n = (counts[groupID] or 0) + 1
	counts[groupID] = n
	if n == minimumInstances and not (current and current.groupID == groupID) then
		queued[groupID] = {materials = materials, key = key, groupID = groupID, defID = math.abs(groupID)}
		meshes.pending = true
	end
end

function meshes.Remove(groupID)
	counts[groupID] = (counts[groupID] or 1) - 1
end

local function update(vertices, indices, definitions, flush, debugmode)
	if current then
		current.delay = current.delay - 1
		if current.delay > 0 then return end
		if counts[current.groupID] >= minimumInstances then
			promote(current, vertices, definitions, flush, debugmode)
		end
		current = nil
	end
	local groupID, job = next(queued)
	if not groupID then
		meshes.pending = false
		return
	end
	queued[groupID] = nil
	if counts[groupID] < minimumInstances then return end
	if not shader then initialize(vertices, indices) end
	capture(job.defID)
	current = job
	current.delay = 3
end

function meshes.Reset()
	if shader then gl.DeleteShader(shader) end
	if captureVAO then captureVAO:Delete() end
	if scratch then scratch:Delete() end
	shader, captureVAO, scratch, current = nil, nil, nil, nil
	counts, queued, meshes.pending = {}, {}, false
end

function meshes.Update(...)
	local ok, err = pcall(update, ...)
	if not ok then
		Spring.Echo("[CUS GL4] Keeping multi-draw for remaining meshes", err)
		meshes.Reset()
		shader = false
	end
end

return meshes
