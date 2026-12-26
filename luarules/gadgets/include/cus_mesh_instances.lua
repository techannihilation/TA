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

local function promote(job, vertices, definitions, flush, debugmode)
	-- Read just the header once, several frames after submission. A model
	-- too large for the scratch buffer stays in the ordinary multi-draw.
	local header = scratch:Download(-1, 0, 1, true)
	local count = header[1]
	if count == 0 or count ~= header[2] or count > (scratchSize - 1) * 4 then return end
	local batch = job.materials[job.key]
	if not batch or batch.numobjects < minimumInstances then return end
	local mesh = gl.GetVBO(GL.ELEMENT_ARRAY_BUFFER, false)
	mesh:Define(count + 4, GL.UNSIGNED_INT)
	if not scratch:CopyTo(mesh, (count + 4) * 4) then return end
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
	job.materials[-job.defID] = dedicated
	job.materials[job.key] = remaining
	if debugmode then
		Spring.Echo("[CUS GL4] Instanced", job.defID, dedicated.numobjects, count, remaining and remaining.numobjects or 0)
	end
end

function meshes.Add(materials, key, defID)
	if shader == false then return end
	local n = (counts[defID] or 0) + 1
	counts[defID] = n
	if n == minimumInstances and not (current and current.defID == defID) then
		queued[defID] = {materials = materials, key = key, defID = defID}
		meshes.pending = true
	end
end

function meshes.Remove(defID)
	counts[defID] = (counts[defID] or 1) - 1
end

local function update(vertices, indices, definitions, flush, debugmode)
	if current then
		current.delay = current.delay - 1
		if current.delay > 0 then return end
		if counts[current.defID] >= minimumInstances then
			promote(current, vertices, definitions, flush, debugmode)
		end
		current = nil
	end
	local defID, job = next(queued)
	if not defID then
		meshes.pending = false
		return
	end
	queued[defID] = nil
	if counts[defID] < minimumInstances then return end
	if not shader then initialize(vertices, indices) end
	capture(defID)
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
