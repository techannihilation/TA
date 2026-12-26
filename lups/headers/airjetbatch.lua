-- One indexed exhaust mesh per emitter layout, instanced once per visible unit.
-- Recoil updates the piece transforms on the GPU independently of the ID list.
local vertex = [[
layout(location = 0) in vec4 corner;
layout(location = 1) in vec4 jitter;
layout(location = 2) in vec3 direction;
layout(location = 3) in vec4 tintSpeed;
layout(location = 4) in vec4 pieces;
layout(location = 5) in uvec4 instanceData;

uniform float timer;
varying float distortion;
#ifdef THUND
varying vec2 dir;
varying vec3 color;
#else
varying vec4 texCoords;
#endif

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

void main() {
    Transform nozzle = emitterTransform();
    vec4 center = gl_ModelViewMatrix * vec4(nozzle.trSc.xyz, 1.0);
    vec3 axis = normalize(mat3(gl_ModelViewMatrix) * RotateByQuaternion(nozzle.quat, direction));
    vec3 side = normalize(cross(normalize(-center.xyz), axis));
    vec2 offset = corner.xy;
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

local function upload(mesh)
  if mesh.count > mesh.capacity then
    releaseInstances(mesh)
    mesh.capacity = math.max(16, mesh.count, mesh.capacity * 2)
    mesh.instances = assert(gl.GetVBO(GL.ARRAY_BUFFER, true))
    mesh.instances:Define(mesh.capacity, instanceLayout)
    mesh.vao = assert(gl.GetVAO())
    mesh.vao:AttachVertexBuffer(mesh.vertices)
    mesh.vao:AttachIndexBuffer(mesh.indices)
    mesh.vao:AttachInstanceBuffer(mesh.instances)
  end
  for i = #mesh.ids, mesh.count + 1, -1 do mesh.ids[i] = nil end
  mesh.instances:InstanceDataFromUnitIDs(mesh.ids, 5)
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

  local meshes, individual, active = {}, {}, {}
  class.batchChanges = {}
  local defaults = class.Default
  local function release()
    if not color then return end
    for _, mesh in pairs(meshes) do releaseMesh(mesh) end
    gl.DeleteShader(color)
    if warp then gl.DeleteShader(warp) end
    color, warp = nil, nil
    meshes, individual, active = {}, {}, {}
    class.batchChanges = nil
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
        mesh = {ids = {}, count = 0, capacity = 0}
        meshes[key] = mesh
        createMesh(mesh, unitID, group)
      end
      -- A recycled unit ID can refer to a different engine transform offset.
      state.mesh, mesh.changed = mesh, true
    end
    local slot = mesh.count + 1
    mesh.count = slot
    state.slot = slot
    if mesh.ids[slot] ~= unitID then
      mesh.ids[slot], mesh.changed = unitID, true
    end
    return true
  end

  local instanceCount = 0
  -- Recoil refreshes transforms after LuaUI Update, only for non-icon draws.
  local getDrawFlag = Spring.GetUnitDrawFlag
  local function transformReady(unitID)
    local flag = getDrawFlag(unitID) or 0
    return flag > 0 and flag < 128
  end

  local function checkTransform(unitID, group)
    local state = group and group.batchState
    if state and state.visible and state.ready ~= transformReady(unitID) then
      class.batchChanges[unitID] = true
    end
  end

  local function updateGroup(groups, unitID, group)
    local state = group.batchState
    local slot = state and state.slot
    local batched = false
    if group.visible and state and state.visible then
      -- A newly visible jet may already have a valid transform without a
      -- draw flag change this frame.
      state.ready = transformReady(unitID)
      batched = state.ready and (slot or assignMesh(unitID, group, state))
    end
    if slot and not batched then
      -- Keep the instance array dense without shifting the remaining jets.
      local mesh = state.mesh
      local last = mesh.count
      if slot ~= last then
        local moved = mesh.ids[last]
        mesh.ids[slot] = moved
        groups[moved].batchState.slot = slot
        mesh.changed = true
      end
      mesh.ids[last], mesh.count, state.slot = nil, last - 1, nil
    end
    if group.visible and not batched then
      individual[unitID] = group
    elseif individual[unitID] then
      individual[unitID] = nil
    end
  end

  local function updateBatch(groups)
    if class.batchDirty then
      -- Adding/removing emitters can invalidate layouts and recycle unit IDs.
      for _, mesh in pairs(meshes) do mesh.count = 0 end
      individual, class.batchChanges = {}, {}
      for unitID, group in pairs(groups) do
        if group.batchState then group.batchState.slot = nil end
        if group.visible and group[1] then updateGroup(groups, unitID, group) end
      end
      class.batchDirty = false
    else
      local changes = class.batchChanges
      for unitID in pairs(changes) do
        local group = groups[unitID]
        if group then updateGroup(groups, unitID, group) end
        changes[unitID] = nil
      end
    end

    instanceCount = 0
    for i = #active, 1, -1 do active[i] = nil end
    for key, mesh in pairs(meshes) do
      if mesh.count > 0 then
        instanceCount = instanceCount + mesh.count
        if mesh.changed or mesh.count ~= #mesh.ids then
          upload(mesh)
          mesh.changed = false
        end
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
    if instanceCount == 0 and not class.batchDirty and not next(class.batchChanges)
        and not next(individual) then return individual end
    local lo, hi = Spring.GetDrawFrame()
    local frame = hi * 65536 + lo
    if frame ~= lastFrame or class.batchDirty then
      -- A rebuild already checks every visible transform. The engine diff
      -- covers one draw only, so use it on consecutive frames of large batches.
      if not class.batchDirty then
        if instanceCount >= 256 and lastFrame and frame == lastFrame + 1 then
          local changed = Spring.GetRenderUnitsDrawFlagChanged()
          for i = 1, #changed do
            local id = changed[i]
            checkTransform(id, groups[id])
          end
        else
          for id, group in pairs(groups) do checkTransform(id, group) end
        end
      end
      lastFrame = frame
      if class.batchDirty or next(class.batchChanges) then
        local ok, err = pcall(updateBatch, groups)
        if not ok then
          Spring.Echo("LUPS: disabling AirJet instancing", err)
          class.DrawBatch = nil
          release()
          return groups
        end
      end
    end
    if #active > 0 then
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
      if beginThund then
        class.EndDraw()
      else
        gl.UseShader(0)
        gl.Texture(1, false)
        gl.Texture(2, false)
        if not distortion then gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA) end
      end
    end
    return individual
  end

  return draw, release
end
