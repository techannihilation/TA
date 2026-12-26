function widget:GetInfo()
  return {
    name = "Deferred rendering",
    version = 4,
    desc = "Draws dynamic point lights, beams and cannon glows in instanced batches.",
    author = "beherith, aeonios, Tech Annihilation contributors",
    license = "GPL V2",
    layer = -1000000000,
    enabled = true,
  }
end

local collectors = {}
local beamLights, pointLights = {}, {}
local beamLightCount, pointLightCount = 0, 0
local points = {data = {}, capacity = 0, layout = {
  {id = 0, name = "positionRadius", size = 4},
  {id = 1, name = "colorGlow", size = 4},
}}
local beams = {data = {}, capacity = 0, layout = {
  points.layout[1], points.layout[2],
  {id = 2, name = "beamVector", size = 3},
}}
local glowShader, firstGlow, lastGlow, lastCollector, energyLights
local sceneDepth, distantEnergy
local textures = {
  "$model_gbuffer_normtex", "$model_gbuffer_zvaltex",
  "$map_gbuffer_normtex", "$map_gbuffer_zvaltex", "$model_gbuffer_spectex",
}

local function register(fn)
  for i = 1, #collectors do
    if collectors[i] == fn then return end
  end
  collectors[#collectors + 1] = fn
end

local function unregister(fn)
  for i = 1, #collectors do
    if collectors[i] == fn then
      table.remove(collectors, i)
      return
    end
  end
end

local function clearBuffers(batch)
  if batch.vao then batch.vao:Delete() end
  if batch.vbo then batch.vbo:Delete() end
  batch.vao, batch.vbo, batch.capacity = nil, nil, 0
end

local function resize(batch, count)
  local capacity = math.max(64, count, batch.capacity * 2)
  clearBuffers(batch)
  batch.vbo = assert(gl.GetVBO(GL.ARRAY_BUFFER, true), "Cannot allocate instance buffer")
  batch.vbo:Define(capacity, batch.layout)
  batch.vao = assert(gl.GetVAO(), "Cannot allocate vertex array")
  batch.vao:AttachInstanceBuffer(batch.vbo)
  batch.capacity = capacity
end

local function initShaders()
  local path = "LuaUI/Widgets/Shaders/deferredLights."
  local vertex = assert(VFS.LoadFile(path .. "vert.glsl"))
  local fragment = assert(VFS.LoadFile(path .. "frag.glsl"))
  local header = "#version 430 core\n" .. gl.GetEngineUniformBufferDef(0) .. "\n" .. gl.GetEngineUniformBufferDef(1) .. "\n"
  if Platform.glSupportClipSpaceControl then header = header .. "#define CLIP_CONTROL\n" end
  local function compile(mode)
    local shader = gl.CreateShader({vertex = header .. mode .. vertex, fragment = header .. mode .. fragment})
    if not shader then error(gl.GetShaderLog()) end
    return shader
  end
  points.shader = compile("")
  beams.shader = compile("#define BEAM\n")
  glowShader = compile("#define GLOW\n")
end

function widget:Initialize()
  if Spring.GetConfigInt("AllowDeferredMapRendering", 0) == 0 or Spring.GetConfigInt("AllowDeferredModelRendering", 0) == 0 then
    Spring.Echo("Dynamic lighting requires deferred map and model rendering.")
    widgetHandler:RemoveWidget(self)
    return
  end
  local ok, err = pcall(initShaders)
  if not ok then
    Spring.Echo("Deferred lighting shader error", err)
    widgetHandler:RemoveWidget(self)
    return
  end
  WG.DeferredLighting_RegisterFunction = register
  WG.DeferredLighting_UnregisterFunction = unregister
end

function widget:ViewResize()
  if sceneDepth then gl.DeleteTexture(sceneDepth) end
  sceneDepth = nil
end

function widget:Shutdown()
  self:ViewResize()
  WG.DeferredLighting_RegisterFunction = nil
  WG.DeferredLighting_UnregisterFunction = nil
  WG.deferredLightsActive = nil
  clearBuffers(points)
  clearBuffers(beams)
  if points.shader then gl.DeleteShader(points.shader) end
  if beams.shader then gl.DeleteShader(beams.shader) end
  if glowShader then gl.DeleteShader(glowShader) end
  points.shader, beams.shader, glowShader = nil, nil, nil
end

-- Keep the high-water mark of the Lua arrays and upload only the live prefix.
-- Cannon billboards reuse the same point data, including the original glow radius.
local function upload(batch, lights, count)
  if count == 0 then return end
  if count > batch.capacity then resize(batch, count) end
  local data, n = batch.data, 0
  local beam = batch == beams
  for i = 1, count do
    local light = lights[i]
    local param, mul = light.param, light.colMult
    data[n+1], data[n+2], data[n+3], data[n+4] = light.px, light.py, light.pz, param.radius
    data[n+5], data[n+6], data[n+7] = param.r * mul, param.g * mul, param.b * mul
    if beam then
      data[n+8], data[n+9], data[n+10], data[n+11] = 0, light.dx, light.dy, light.dz
      n = n + 11
    else
      local glow = param.type == "Cannon" and not param.gib and param.glowradius or 0
      if glow > 0 then firstGlow, lastGlow = firstGlow or i, i end
      data[n+8] = glow
      n = n + 8
    end
  end
  batch.vbo:Upload(data, -1, 0, 1, n)
end

function widget:Update()
  local prevBeams, prevPoints = beamLightCount, pointLightCount
  beamLightCount, pointLightCount = 0, 0
  local effects = WG.lighteffects
  energyLights = WG.Lups and WG.Lups.DrawEnergyLights
  if energyLights and (not effects or not effects.getDeferred()) then energyLights = nil end
  -- Keep reactor lighting stable across muzzle flashes. Only nearby reactors
  -- need the material buffers. Other light sources always use the full pass.
  distantEnergy = energyLights and WG.Lups.distantEnergy and sceneDepth ~= false
  local needsMaterials = energyLights ~= nil and not distantEnergy
  if effects and effects.collect then
    local unchanged
    beamLights, beamLightCount, pointLights, pointLightCount, unchanged = effects.collect(beamLights, 0, pointLights, 0)
    -- Recoil can draw many frames between two simulation ticks. The GPU
    -- projects the same world data against the current camera every draw.
    if unchanged and #collectors == 0 and lastCollector == effects.collect
        and beamLightCount == prevBeams and pointLightCount == prevPoints then
      WG.deferredLightsActive = needsMaterials or beamLightCount + pointLightCount > 0
      return
    end
  end
  lastCollector = #collectors == 0 and effects and effects.collect or nil
  for i = 1, #collectors do
    beamLights, beamLightCount, pointLights, pointLightCount = collectors[i](beamLights, beamLightCount, pointLights, pointLightCount)
  end
  for i = beamLightCount + 1, prevBeams do beamLights[i] = nil end
  for i = pointLightCount + 1, prevPoints do pointLights[i] = nil end
  firstGlow, lastGlow = nil, nil
  WG.deferredLightsActive = needsMaterials or beamLightCount + pointLightCount > 0
  upload(points, pointLights, pointLightCount)
  upload(beams, beamLights, beamLightCount)
end

function widget:DrawWorld()
  if not firstGlow then return end
  gl.Blending(GL.SRC_ALPHA, GL.ONE)
  gl.Texture(0, "LuaUI/Images/glow2.dds")
  gl.UseShader(glowShader)
  -- Exclude the explosion and muzzle flash tail from the billboard pass.
  points.vao:DrawArrays(GL.TRIANGLE_STRIP, 4, 0, lastGlow - firstGlow + 1, firstGlow - 1)
  gl.UseShader(0)
  gl.Texture(0, false)
  gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
end

function widget:DrawScreenEffects()
  -- LUPS refreshes visibility after Update. Never reuse a hidden or unloaded batch.
  local energyEffects = energyLights and WG.Lups and WG.Lups.DrawEnergyLights == energyLights and WG.lighteffects
  if not energyEffects and beamLightCount + pointLightCount == 0 then return end
  if energyEffects and distantEnergy then
    -- Reconstruct nearby surfaces from forward depth, including moving units.
    local w, h, x, y = Spring.GetViewGeometry()
    if not sceneDepth then
      sceneDepth = gl.CreateTexture(w, h, {
        format = 0x81A6, -- GL_DEPTH_COMPONENT24
        min_filter = GL.NEAREST, mag_filter = GL.NEAREST,
      }) or false
    end
    if sceneDepth then
      gl.CopyToTexture(sceneDepth, 0, 0, x, y, w, h)
    else
      energyEffects = nil -- Request the material buffers on the next Update.
    end
  end
  gl.Blending(GL.SRC_ALPHA, GL.ONE)
  if WG.deferredLightsActive then
    for i = 1, #textures do gl.Texture(i - 1, textures[i]) end
  end
  if beamLightCount > 0 then
    gl.UseShader(beams.shader)
    beams.vao:DrawArrays(GL.TRIANGLE_STRIP, 4, 0, beamLightCount)
  end
  if pointLightCount > 0 then
    gl.UseShader(points.shader)
    points.vao:DrawArrays(GL.TRIANGLE_STRIP, 4, 0, pointLightCount)
  end
  if energyEffects then
    if distantEnergy then gl.Texture(3, sceneDepth) end
    energyLights(energyEffects, distantEnergy)
  end
  gl.UseShader(0)
  if WG.deferredLightsActive then
    for i = 1, #textures do gl.Texture(i - 1, false) end
  else
    gl.Texture(3, false)
  end
  gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
end
