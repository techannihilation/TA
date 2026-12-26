-- One indexed exhaust mesh per emitter layout, instanced once per visible unit.
-- Recoil updates the piece transforms on the GPU independently of the ID list.
local vertex = [[
layout(location = 0) in vec4 corner;
layout(location = 1) in vec4 jitter;
layout(location = 3) in vec4 tintSpeed;
#ifdef EDGE
layout(location = 2) in vec4 axisWidth;
layout(location = 4) in vec4 originLength;
#else
layout(location = 2) in vec3 direction;
layout(location = 4) in vec4 pieces;
layout(location = 5) in uvec4 instanceData;
#endif

uniform float timer;
varying float distortion;
#ifdef THUND
varying vec2 dir;
varying vec3 color;
#else
varying vec4 texCoords;
#endif

#ifndef EDGE
Transform emitterTransform() {
    uint base = instanceData.x;
    uint piece = uint(pieces.x);
    // Scripts hide some empty nozzle markers. Recoil zeroes their transforms.
    // Recover their static offsets relative to the nearest animated parent.
    for (int i = 0; i < 4; ++i) {
        uint anchor = uint(pieces[i]);
        if (transforms[base + 2u * anchor + 3u].trSc.w != 0.0) {
            Transform world = GetPieceWorldTransform(base, anchor);
            if (i == 0) return world;
            Transform parent = GetStaticPieceModelTransform(instanceData.w, anchor);
            Transform nozzle = GetStaticPieceModelTransform(instanceData.w, piece);
            return ApplyTransform(world, ApplyTransform(InvertTransformAffine(parent), nozzle));
        }
    }
    return ApplyTransform(GetModelWorldTransform(base), GetStaticPieceModelTransform(instanceData.w, piece));
}
#endif

void main() {
#ifdef EDGE
    vec4 center = gl_ModelViewMatrix * vec4(originLength.xyz, 1.0);
    vec3 axis = normalize(mat3(gl_ModelViewMatrix) * axisWidth.xyz);
    vec2 offset = corner.xy * vec2(originLength.w, axisWidth.w);
#else
    Transform nozzle = emitterTransform();
    vec4 center = gl_ModelViewMatrix * vec4(nozzle.trSc.xyz, 1.0);
    vec3 axis = normalize(mat3(gl_ModelViewMatrix) * RotateByQuaternion(nozzle.quat, direction));
    vec2 offset = corner.xy;
#endif
    vec3 side = normalize(cross(-center.xyz, axis));
#ifdef THUND
    gl_TexCoord[1] = corner.zwzw;
    color = tintSpeed.rgb;
#else
    texCoords = corner.zwzw;
#ifdef DISTORTION
    offset *= jitter.yx;
    texCoords.pq *= 0.8;
    texCoords.p *= jitter.z;
    texCoords.pq += 0.2 * timer * tintSpeed.w;
#else
    texCoords.q += timer * tintSpeed.w;
    gl_FrontColor = vec4(tintSpeed.rgb, 1.0);
#endif
#endif
    distortion = jitter.w;
    center.xyz += offset.x * axis + offset.y * side;
    gl_Position = gl_ProjectionMatrix * center;
#ifdef THUND
    float depth = gl_Position.z * 0.005;
    dir = axis.xy / max(depth * depth, jitter.x);
#endif
}
]]

local attributes = {
  {id = 0, name = "corner", size = 4},
  {id = 1, name = "jitter", size = 4},
  {id = 2, name = "direction", size = 3},
  {id = 3, name = "tintSpeed", size = 4},
  {id = 4, name = "pieces", size = 4},
}
local instanceLayout = {{id = 5, name = "instanceData", size = 4, type = GL.UNSIGNED_INT}}

-- A visible exhaust can extend beyond Recoil's model frustum. The engine
-- skips updating the transform SSBO there. Batch these additive quads using
-- the same two matrices as gl.UnitMultMatrix and gl.UnitPieceMultMatrix.
local edgeLayout = {
  {id = 1, name = "jitter", size = 4},
  {id = 2, name = "axisWidth", size = 4},
  {id = 3, name = "tintSpeed", size = 4},
  {id = 4, name = "originLength", size = 4},
}
local getWorld, getPiece = Spring.GetUnitTransformMatrix, Spring.GetUnitPieceMatrix
local function appendEdge(data, n, id, group)
  local a,b,c,_, d,e,f,_, g,h,i,_, tx,ty,tz = getWorld(id)
  if not a then return end
  for k = 1, #group do
    local jet = group[k]
    local r,s,t,_, u,v,w,_, l,m,o,_, x,y,z = getPiece(id, jet.piecenum)
    if not r then return end
    local dir, color = jet.emitVector, jet.color
    local dx, dy, dz = dir[1], dir[2], -dir[3]
    local vx = r*dx + u*dy + l*dz
    local vy = s*dx + v*dy + m*dz
    local vz = t*dx + w*dy + o*dz
    data[n+1], data[n+2], data[n+3], data[n+4] = jet.jitterWidthScale, jet.jitterLengthScale, jet.width/jet.length, jet.distortion
    data[n+5], data[n+6], data[n+7], data[n+8] = a*vx+d*vy+g*vz, b*vx+e*vy+h*vz, c*vx+f*vy+i*vz, jet.width
    data[n+9], data[n+10], data[n+11], data[n+12] = color[1], color[2], color[3], jet.animSpeed
    data[n+13], data[n+14], data[n+15], data[n+16] = a*x+d*y+g*z+tx, b*x+e*y+h*z+ty, c*x+f*y+i*z+tz, jet.length
    n = n + 16
  end
  return n
end

local function createMesh(mesh, unitID, group)
  local vertices, indices, definitions = {}, {}, {}
  local pieceMap = Spring.GetUnitPieceMap(unitID)
  for i = 1, #group do
    local jet = group[i]
    definitions[i] = jet.definition
    local piece = jet.piecenum
    local parents = {piece - 1}
    for j = 2, 4 do
      local info = Spring.GetUnitPieceInfo(unitID, piece)
      piece = pieceMap[info.parent] or piece
      parents[j] = piece - 1
    end
    local w, l = jet.width, jet.length
    local dir, color = jet.emitVector, jet.color
    local function addCorner(x, y, s, t)
      local n = #vertices
      vertices[n+1], vertices[n+2], vertices[n+3], vertices[n+4] = x, y, s, t
      vertices[n+5], vertices[n+6] = jet.jitterWidthScale or jet.distortionMax, jet.jitterLengthScale or 1
      vertices[n+7], vertices[n+8] = w/l, jet.distortion
      -- Match gl.Scale(1, 1, -1) on the original piece matrix.
      vertices[n+9], vertices[n+10], vertices[n+11] = dir[1], dir[2], -dir[3]
      vertices[n+12], vertices[n+13], vertices[n+14], vertices[n+15] = color[1], color[2], color[3], jet.animSpeed or 1
      vertices[n+16], vertices[n+17], vertices[n+18], vertices[n+19] = parents[1], parents[2], parents[3], parents[4]
    end
    addCorner(-l, -w, 1, 0)
    addCorner(0, -w, 1, 1)
    addCorner(0, w, 0, 1)
    addCorner(-l, w, 0, 0)
    local n, k = #indices, (i-1)*4
    indices[n+1], indices[n+2], indices[n+3] = k, k+1, k+2
    indices[n+4], indices[n+5], indices[n+6] = k, k+2, k+3
  end
  mesh.vertices = assert(gl.GetVBO(GL.ARRAY_BUFFER, false))
  mesh.indices = assert(gl.GetVBO(GL.ELEMENT_ARRAY_BUFFER, false))
  mesh.vertices:Define(#group * 4, attributes)
  mesh.vertices:Upload(vertices)
  mesh.indices:Define(#indices)
  mesh.indices:Upload(indices)
  mesh.indexCount, mesh.definitions = #indices, definitions
end

local function releaseInstances(mesh)
  if mesh.vao then mesh.vao:Delete() end
  if mesh.instances then mesh.instances:Delete() end
  mesh.vao, mesh.instances = nil, nil
end

local function releaseMesh(mesh)
  releaseInstances(mesh)
  if mesh.vertices then mesh.vertices:Delete() end
  if mesh.indices then mesh.indices:Delete() end
end

-- Slot offsets in InstanceDataFromUnitIDs are zero-based. Copy only surviving
-- swaps and the appended tail, with one full upload for dense changes.
local tail = {}
local function upload(mesh)
  local n, ids, moved, first = mesh.count, mesh.ids, mesh.moved, mesh.first
  mesh.first = nil
  if n > mesh.capacity then
    releaseInstances(mesh)
    mesh.capacity = math.max(16, n, mesh.capacity * 2)
    mesh.instances = assert(gl.GetVBO(GL.ARRAY_BUFFER, true))
    mesh.instances:Define(mesh.capacity, instanceLayout)
    mesh.vao = assert(gl.GetVAO())
    mesh.vao:AttachVertexBuffer(mesh.vertices)
    mesh.vao:AttachIndexBuffer(mesh.indices)
    mesh.vao:AttachInstanceBuffer(mesh.instances)
    first = 1
  elseif #moved >= 32 and #moved * 32 >= n then
    first = 1
  end
  for i = #moved, 1, -1 do
    local slot = moved[i]
    moved[i] = nil
    if slot <= n and (not first or slot < first) then
      mesh.instances:InstanceDataFromUnitIDs(ids[slot], 5, slot - 1)
    end
  end
  if not first or first > n then return end
  if first == 1 then
    mesh.instances:InstanceDataFromUnitIDs(ids, 5)
  elseif first == n then
    mesh.instances:InstanceDataFromUnitIDs(ids[n], 5, n - 1)
  else
    for i = first, n do tail[i - first + 1] = ids[i] end
    mesh.instances:InstanceDataFromUnitIDs(tail, 5, first - 1)
    for i = #tail, 1, -1 do tail[i] = nil end
  end
end

local function detach(state)
  local mesh, slot = state.mesh, state.slot
  local last = mesh.count
  if slot ~= last then
    mesh.ids[slot], mesh.states[slot] = mesh.ids[last], mesh.states[last]
    mesh.states[slot].slot = slot
    mesh.moved[#mesh.moved + 1] = slot
  end
  mesh.ids[last], mesh.states[last] = nil, nil
  mesh.count, state.slot = last - 1, nil
end

local function matches(mesh, group)
  if #mesh.definitions ~= #group then return false end
  for i = 1, #group do
    if mesh.definitions[i] ~= group[i].definition then return false end
  end
  return true
end

return function(class, geometry, colorFragment, distortionFragment, setupThund)
  local luaShader = VFS.Include("LuaUI/Widgets/Include/LuaShader.lua")
  local header = "#version 430 compatibility\n"
  local source = gl.GetEngineUniformBufferDef(0) .. "\n" .. gl.GetEngineUniformBufferDef(1)
      .. "\n" .. luaShader.GetQuaternionDefs() .. vertex
  local function compile(define, fragment)
    local shader = gl.CreateShader({
      vertex = header .. define .. source, fragment = header .. fragment,
      uniformInt = {noiseMap = 1, mask = 2},
    })
    if not shader then
      Spring.Echo("LUPS: AirJet instancing unavailable", gl.GetShaderLog())
      return
    end
    return shader, gl.GetUniformLocation(shader, "timer")
  end
  local color, colorTime = compile(setupThund and "#define THUND\n" or "", colorFragment)
  if not color then return end
  local warp, warpTime, warpScale, beginThund
  if setupThund then
    beginThund = setupThund(color)
  else
    warp, warpTime = compile("#define DISTORTION\n", distortionFragment)
    if not warp then gl.DeleteShader(color) return end
    warpScale = gl.GetUniformLocation(warp, "refractionScale")
  end

  -- Preserve the individual path for custom textures, partial groups and
  -- ThundAirJet's screen-dependent blending. Small sets need no extra VBO.
  local edge, edgeColor, edgeTime, edgeWarp, edgeWarpTime, edgeScale
  if not setupThund and getWorld and getPiece then
    edgeColor, edgeTime = compile("#define EDGE\n", colorFragment)
    edgeWarp, edgeWarpTime = compile("#define EDGE\n#define DISTORTION\n", distortionFragment)
    if edgeColor and edgeWarp then
      local Batch = VFS.Include("lups/headers/instancebatch.lua")
      edge = Batch.new({-1,-1,1,0, 0,-1,1,1, 0,1,0,1, -1,1,0,0}, {0,1,2, 0,2,3}, edgeLayout, {attributes[1]})
      edgeScale = gl.GetUniformLocation(edgeWarp, "refractionScale")
    end
  end
  local meshes, individual, active = {}, {}, {}
  local instanceCount, individualCount = 0, 0
  local edgeFrame, rest = nil, {}
  local function collectEdges(frame)
    if edgeFrame == frame then return rest end
    for id in pairs(rest) do rest[id] = nil end
    local size = 0
    for id, group in pairs(individual) do
      local state = group.batchState
      local nextSize
      if state and state.visible and not state.ready then
        nextSize = appendEdge(edge.data, size, id, group)
      end
      if nextSize then size = nextSize else rest[id] = group end
    end
    edge.count = size / 16
    if size > 0 then
      edge:Reserve(edge.count)
      edge.instances:Upload(edge.data, -1, 0, 1, size)
    end
    edgeFrame = frame
    return rest
  end
  class.batchChanges = {}
  local defaults = class.Default
  -- The group may be gone by the next draw, or its ID already reused.
  -- Detach now, while its old slot is known, and defer all GL work.
  function class.InvalidateGroup(unitID, group)
    local state = group.batchState
    if state and state.slot then detach(state) end
    if individual[unitID] then
      individual[unitID] = nil
      individualCount = individualCount - 1
    end
    class.batchChanges[unitID] = true
  end

  local function release()
    if not color then return end
    for _, mesh in pairs(meshes) do releaseMesh(mesh) end
    if edge then edge:Delete() end
    if edgeColor then gl.DeleteShader(edgeColor) end
    if edgeWarp then gl.DeleteShader(edgeWarp) end
    gl.DeleteShader(color)
    if warp then gl.DeleteShader(warp) end
    color, warp = nil, nil
    meshes, individual, active = {}, {}, {}
    class.batchChanges, class.InvalidateGroup = nil, nil
  end

  -- A given unit type can change its emitter layout on a quality change.
  -- Reuse the mesh across camera pans, but never mix differing layouts.
  local function assignMesh(unitID, group, state)
    local key = group[1].definition
    local mesh = meshes[key]
    if not mesh or state.mesh ~= mesh then
      if mesh and not matches(mesh, group) then
        if mesh.count > 0 then return false end
        releaseMesh(mesh)
        mesh = nil
      end
      if not mesh then
        mesh = {ids = {}, states = {}, moved = {}, count = 0, capacity = 0}
        meshes[key] = mesh
        createMesh(mesh, unitID, group)
      end
      state.mesh = mesh
    end
    local slot = mesh.count + 1
    mesh.count = slot
    state.slot = slot
    mesh.ids[slot], mesh.states[slot] = unitID, state
    if not mesh.first or slot < mesh.first then mesh.first = slot end
    return true
  end

  -- Recoil refreshes transforms after LuaUI Update, only for non-icon draws.
  local getDrawFlag = Spring.GetUnitDrawFlag
  local function transformReady(unitID)
    local flag = getDrawFlag(unitID) or 0
    return flag > 0 and flag < 128
  end

  local function checkTransform(unitID, group)
    local state = group and group.batchState
    if state and state.visible then
      local ready = transformReady(unitID)
      if state.ready ~= ready then
        -- Pass the checked state through the change queue. A plain true
        -- still requests a fresh flag for a newly visible/replaced group.
        state.ready = ready
        class.batchChanges[unitID] = state
      end
    end
  end

  local function updateGroup(unitID, group)
    local state = group.batchState
    local slot = state and state.slot
    local batched = false
    if group.visible and state and state.visible then
      -- A newly visible jet may already have a valid transform without a
      -- draw flag change this frame.
      if class.batchChanges[unitID] ~= state then state.ready = transformReady(unitID) end
      batched = state.ready and (slot or assignMesh(unitID, group, state))
    end
    if slot and not batched then detach(state) end
    if group.visible and not batched then
      if not individual[unitID] then individualCount = individualCount + 1 end
      individual[unitID] = group
    elseif individual[unitID] then
      individual[unitID] = nil
      individualCount = individualCount - 1
    end
  end

  local function updateBatch(groups)
    local changes, count = class.batchChanges, 0
    for unitID in pairs(changes) do
      local group = groups[unitID]
      if group and group[1] then updateGroup(unitID, group) end
      changes[unitID] = nil
      count = count + 1
    end
    -- Avoid scanning a large empty hash on every draw after a mass spawn.
    if count > 64 then class.batchChanges = {} end

    instanceCount = 0
    edgeFrame = nil
    for i = #active, 1, -1 do active[i] = nil end
    for key, mesh in pairs(meshes) do
      if mesh.first or mesh.moved[1] then upload(mesh) end
      if mesh.count > 0 then
        instanceCount = instanceCount + mesh.count
        active[#active+1] = mesh
      elseif not geometry[key] then
        releaseMesh(mesh)
        meshes[key] = nil
      end
    end
  end

  local lastFrame
  local function draw(groups, extension, layer)
    if layer ~= defaults.layer then return groups end
    local empty = instanceCount == 0 and individualCount == 0
    if empty and not next(class.batchChanges) then return individual end
    local lo, hi = Spring.GetDrawFrame()
    local frame = hi * 65536 + lo
    if frame ~= lastFrame then
      -- The engine diff covers one draw only. Newly visible jets already
      -- check their transforms in updateGroup.
      if not empty then
        if instanceCount + individualCount >= 256 and lastFrame and frame == lastFrame + 1 then
          local changed = LupsChangedUnits(frame)
          for i = 1, #changed do
            local id = changed[i]
            checkTransform(id, groups[id])
          end
        else
          -- A mostly offscreen fleet may have thousands of invisible
          -- groups. Only drawn instances and fallbacks need a flag check.
          for i = 1, #active do
            local mesh = active[i]
            for j = 1, mesh.count do
              local id = mesh.ids[j]
              checkTransform(id, groups[id])
            end
          end
          for id, group in pairs(individual) do checkTransform(id, group) end
        end
      end
      lastFrame = frame
    end
    if next(class.batchChanges) then
      local ok, err = pcall(updateBatch, groups)
      if not ok then
        Spring.Echo("LUPS: disabling AirJet instancing", err)
        class.DrawBatch = nil
        release()
        return groups
      end
    end
    local fallback = individual
    if edge and individualCount >= 8 then
      local ok, result = pcall(collectEdges, frame)
      if ok then
        fallback = result
      else
        Spring.Echo("LUPS: disabling AirJet edge batch", result)
        edge:Delete()
        edge = nil
      end
    end
    local drawEdge = edge and edgeFrame == frame and edge.count > 0
    if #active > 0 or drawEdge then
      local distortion = extension == "Distortion"
      if beginThund then
        beginThund()
      else
        if not distortion then gl.Blending(GL.ONE, GL.ONE) end
        gl.UseShader(distortion and warp or color)
        gl.Uniform(distortion and warpTime or colorTime, Spring.GetGameSeconds())
        if distortion then gl.Uniform(warpScale, LupsJetRefraction()) end
      end
      gl.Texture(1, defaults.texture1)
      gl.Texture(2, distortion and defaults.texture3 or defaults.texture2)
      for i = 1, #active do
        local mesh = active[i]
        mesh.vao:DrawElements(GL.TRIANGLES, mesh.indexCount, 0, mesh.count)
      end
      if drawEdge then
        gl.UseShader(distortion and edgeWarp or edgeColor)
        gl.Uniform(distortion and edgeWarpTime or edgeTime, Spring.GetGameSeconds())
        if distortion then gl.Uniform(edgeScale, LupsJetRefraction()) end
        edge:Draw()
      end
      if beginThund then
        class.EndDraw()
      else
        gl.UseShader(0)
        gl.Texture(1, false)
        gl.Texture(2, false)
        if not distortion then gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA) end
      end
    end
    return fallback
  end

  return draw, release
end
