-- One world-space instance stream per distortion layer. Pack texture ranges
-- together so a change of noise map only costs a bind and a base-instance draw.
local Batch = VFS.Include("lups/headers/instancebatch.lua")
local layout = {
  {id=1, name="birth", size=4},
  {id=2, name="drift", size=4},
  {id=3, name="shape", size=4},
  {id=4, name="impulse", size=4},
  {id=5, name="params", size=4},
  {id=6, name="brightness", size=1},
}
local stride = 21

local function append(data, offset, fx)
  local a, force = fx.attributes, fx.force
  local start = thisGameFrame - fx.frame
  for i = 1, #a, 12 do
    data[offset+1], data[offset+2], data[offset+3], data[offset+4] = a[i], a[i+1], a[i+2], a[i+3]
    data[offset+5], data[offset+6], data[offset+7], data[offset+8] = a[i+4], a[i+5], a[i+6], start+a[i+7]
    data[offset+9], data[offset+10], data[offset+11], data[offset+12] = a[i+8], a[i+9], a[i+10], a[i+11]
    data[offset+13], data[offset+14], data[offset+15], data[offset+16] = force[1], force[2], force[3], fx.forceExp
    data[offset+17], data[offset+18] = fx.speedExp, fx.sizeExp
    data[offset+19], data[offset+20], data[offset+21] = fx.strength * 0.01, fx.scale, fx.heat
    offset = offset + stride
  end
  return offset
end

local function rebuild(batch, groups)
  local ranges, individual = batch.ranges, batch.individual
  for id in pairs(individual) do individual[id] = nil end
  for _, range in pairs(ranges) do
    range.live, range.added = 0, 0
  end
  local world = groups[-1]
  for id, group in pairs(groups) do
    if group.visible and id ~= -1 then individual[id] = group end
  end
  -- A projectile can share group -1 with static emitters. Let LUPS apply
  -- its interpolated transform to just those remaining individual effects.
  local attached = batch.attached
  local n = 0
  if world and world.visible then
    for i = 1, #world do
      local fx = world[i]
      if fx.attributes then
        local range = fx.uploaded
        if fx.visible then
          if not range then
            range = ranges[fx.texture]
            if not range then
              range = {data={}, live=0, added=0, used=0, capacity=0}
              ranges[fx.texture] = range
            end
            range.added = range.added + fx.count
          end
          range.live = range.live + fx.count
        elseif range then
          -- A live particle leaving LOS must disappear immediately.
          range.reset, fx.uploaded = true, nil
        end
      elseif fx.visible then
        n = n + 1
        attached[n] = fx
      end
    end
  end
  for i = #attached, n+1, -1 do attached[i] = nil end
  if n > 0 then individual[-1] = attached end

  -- The shader rejects expired particles. Append only new instances until a
  -- texture range fills up or becomes sparse, then compact the live set.
  local count, capacity, grow = 0, 0, false
  for _, range in pairs(ranges) do
    count = count + range.live
    if range.live > range.capacity then
      range.capacity = math.max(64, 2 * range.live)
      grow = true
    end
    capacity = capacity + range.capacity
  end
  batch.count = count
  if count == 0 then return end
  if grow then batch:Reserve(capacity) end
  local first = 0
  for _, range in pairs(ranges) do
    if grow then
      range.first = first
      first = first + range.capacity
    end
    if grow or range.reset or range.used + range.added > range.capacity or range.used > 2 * range.live then
      range.used, range.reset = 0, true
    end
    range.offset = 0
  end
  for i = 1, #world do
    local fx = world[i]
    if fx.visible and fx.attributes then
      local range = ranges[fx.texture]
      if range.reset or not fx.uploaded then
        range.offset = append(range.data, range.offset, fx)
        fx.uploaded = range
      end
    end
  end
  for _, range in pairs(ranges) do
    if range.offset > 0 then
      batch.instances:Upload(range.data, -1, range.first + range.used, 1, range.offset)
      range.used = range.used + range.offset / stride
    end
    range.reset = false
  end
end

return function(class, vertex, fragment)
  local header = "#version 430 compatibility\n"
  local shader = gl.CreateShader({
    vertex = header .. "#define INSTANCED\n" .. vertex,
    fragment = header .. fragment, uniformInt = {noiseMap = 0},
  })
  if not shader then
    Spring.Echo("LUPS: JitterParticles2 instancing unavailable", gl.GetShaderLog())
    return
  end
  local tick = gl.GetUniformLocation(shader, "tick")
  local layers = {}
  local function draw(groups, extension, layer)
    if class.batchDirty then
      for _, batch in pairs(layers) do batch.dirty = true end
      class.batchDirty = false
    end
    local batch = layers[layer]
    if not batch then
      batch = Batch.new({0,0, 1,0, 1,1, 0,1}, {0,1,2, 0,2,3}, layout)
      batch.ranges, batch.individual, batch.attached = {}, {}, {visible=true}
      batch.dirty = true
      layers[layer] = batch
    end
    if batch.dirty then
      rebuild(batch, groups)
      batch.dirty = false
    end
    if batch.count > 0 then
      gl.UseShader(shader)
      gl.Uniform(tick, thisGameFrame)
      for texture, range in pairs(batch.ranges) do
        if range.live > 0 then
          gl.Texture(0, texture)
          batch.vao:DrawElements(GL.TRIANGLES, batch.indexCount, 0, range.used, 0, range.first)
        end
      end
      gl.Texture(0, false)
      gl.UseShader(0)
    end
    return batch.individual
  end
  local function release()
    for _, batch in pairs(layers) do batch:Delete() end
    gl.DeleteShader(shader)
  end
  return draw, release
end
