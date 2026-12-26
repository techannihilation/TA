-- Particle attributes stay on the GPU between visibility and lifetime changes.
-- Unit transforms come from the engine's interpolated model buffer.
local Batch = VFS.Include("lups/headers/instancebatch.lua")
local LuaShader = VFS.Include("LuaUI/Widgets/Include/LuaShader.lua")
local layout = {
  {id = 1, name = "birth", size = 4},
  {id = 2, name = "drift", size = 4},
  {id = 3, name = "sizeSpin", size = 4},
  {id = 4, name = "startFrame", size = 1},
  {id = 5, name = "instanceData", size = 4, type = GL.UNSIGNED_INT},
}
local stride = 17
local getDrawFlag = Spring.GetUnitDrawFlag

local function append(batch, fx)
  local source, data, ids = fx.attributes, batch.data, batch.ids
  local start = thisGameFrame - fx.frame
  local count = batch.count
  for i = 1, #source, 12 do
    local offset = count * stride
    for j = 1, 12 do data[offset+j] = source[i+j-1] end
    data[offset+13] = start
    -- InstanceDataFromUnitIDs writes these four unsigned values after upload.
    data[offset+14], data[offset+15], data[offset+16], data[offset+17] = 0, 0, 0, 0
    count = count + 1
    ids[count] = fx.unit
  end
  batch.count = count
end

local function rebuild(state, groups)
  for _, batch in pairs(state.batches) do batch.count = 0 end
  state.individual, state.visibleCount = {}, 0
  for unitID, group in pairs(groups) do
    if group.visible then
      state.visibleCount = state.visibleCount + 1
      if group.gpuReady then
        for i = 1, #group do
          local fx = group[i]
          if fx.visible then
            local batch = state.batches[fx.batchKey]
            if not batch then
              batch = Batch.new({0,0, 1,0, 1,1, 0,1}, {0,1,2, 0,2,3}, layout)
              batch.ids, batch.texture, batch.colormap = {}, fx.texture, fx.colormap
              batch.powers = {fx.speedExp, fx.sizeExp, fx.rotExp, fx.ncolors}
              batch.force = {fx.force[1], fx.force[2], fx.force[3], fx.forceExp}
              state.batches[fx.batchKey] = batch
            end
            append(batch, fx)
          end
        end
      else
        state.individual[unitID] = group
      end
    end
  end
  for key, batch in pairs(state.batches) do
    if batch.count == 0 then
      batch:Delete()
      state.batches[key] = nil
    else
      for i = #batch.ids, batch.count+1, -1 do batch.ids[i] = nil end
      batch:Reserve(batch.count)
      batch.instances:Upload(batch.data, -1, 0, 1, batch.count * stride)
      batch.instances:InstanceDataFromUnitIDs(batch.ids, 5)
    end
  end
  state.dirty = false
end

local function refresh(state, unitID, group)
  if group and group.visible and unitID >= 0 then
    -- Piece-local effects need the exact script transform, even on hidden pieces.
    if group.batchState == nil then
      group.batchState = true
      for i = 1, #group do
        if not group[i].batchKey then group.batchState = false break end
      end
    end
    local flag = group.batchState and getDrawFlag(unitID) or 0
    local ready = flag > 0 and flag < 128
    if group.gpuReady ~= ready then
      group.gpuReady, state.dirty = ready, true
    end
  end
end

return function(class, vertex, fragment)
  local header = "#version 430 compatibility\n"
  local shader = gl.CreateShader({
    vertex = header .. "#define INSTANCED\n" .. gl.GetEngineUniformBufferDef(0) .. "\n"
        .. gl.GetEngineUniformBufferDef(1) .. "\n" .. LuaShader.GetQuaternionDefs() .. vertex,
    fragment = header .. fragment, uniformInt = {tex0 = 0},
  })
  if not shader then
    Spring.Echo("LUPS: SimpleParticles2 instancing unavailable", gl.GetShaderLog())
    return
  end
  local tick = gl.GetUniformLocation(shader, "tick")
  local powers = gl.GetUniformLocation(shader, "powers")
  local impulse = gl.GetUniformLocation(shader, "impulse")
  local colors = {}
  for i = 1, 16 do colors[i] = gl.GetUniformLocation(shader, "colormap["..(i-1).."]") end
  local layers = {}
  local function draw(groups, extension, layer)
    if class.batchDirty then
      for _, state in pairs(layers) do state.dirty = true end
      class.batchDirty = false
    end
    local state = layers[layer]
    if not state then
      state = {batches = {}, dirty = true}
      layers[layer] = state
    end
    -- Rebuilding already walks all visible groups. On unchanged draws use
    -- the same one-frame delta as jets and reactor lights for large batches.
    local frame
    if LupsChangedUnits and (state.dirty or state.visibleCount >= 256) then
      local lo, hi = Spring.GetDrawFrame()
      frame = hi * 65536 + lo
    end
    if frame and not state.dirty and state.frame == frame - 1 then
      local changed = LupsChangedUnits(frame)
      for i = 1, #changed do
        local id = changed[i]
        refresh(state, id, groups[id])
      end
    else
      for id, group in pairs(groups) do refresh(state, id, group) end
    end
    state.frame = frame
    if state.dirty then rebuild(state, groups) end
    if next(state.batches) then
      gl.UseShader(shader)
      gl.Blending(GL.ONE, GL.ONE_MINUS_SRC_ALPHA)
      gl.Uniform(tick, thisGameFrame)
      for _, batch in pairs(state.batches) do
        gl.Texture(0, batch.texture)
        gl.Uniform(powers, unpack(batch.powers))
        gl.Uniform(impulse, unpack(batch.force))
        for i = 1, batch.powers[4]+1 do
          local c = batch.colormap[i]
          gl.Uniform(colors[i], c[1], c[2], c[3], c[4])
        end
        batch:Draw()
      end
      class.EndDraw()
    end
    return state.individual
  end
  local function release()
    for _, state in pairs(layers) do
      for _, batch in pairs(state.batches) do batch:Delete() end
    end
    gl.DeleteShader(shader)
  end
  return draw, release
end
