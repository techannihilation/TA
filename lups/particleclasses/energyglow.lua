-- Local additive light around reactor cores and other energy emitters.
-- Unit emitters are owned by LuaUI. Skip the second shader set in LuaRules.
if not widget or not gl.GetVBO or not gl.GetVAO or not gl.GetEngineUniformBufferDef
    or not Spring.GetUnitDrawFlag then return end

local EnergyGlow = {}
EnergyGlow.__index = EnergyGlow

local Batch = VFS.Include("lups/headers/instancebatch.lua")
local LuaShader = VFS.Include("LuaUI/Widgets/Include/LuaShader.lua")
local getDrawFlag = Spring.GetUnitDrawFlag
local layers = {}
local shader, timer, lightShader, lightParams
local origin = {0, 0, 0}
local layout = {
  {id = 1, name = "offsetSize", size = 4},
  {id = 2, name = "tintPiece", size = 4},
  {id = 3, name = "lightMult", size = 1},
  {id = 4, name = "instanceData", size = 4, type = GL.UNSIGNED_INT},
}
local stride = 13

function EnergyGlow.GetInfo()
  return {name = "EnergyGlow", layer = 16, shader = true}
end

function EnergyGlow.Initialize()
  local header = "#version 430 compatibility\n"
  local engine = header .. gl.GetEngineUniformBufferDef(0) .. "\n" .. gl.GetEngineUniformBufferDef(1) .. "\n"
  local emitter = engine .. LuaShader.GetQuaternionDefs() .. [[
      layout(location = 0) in vec2 corner;
      layout(location = 1) in vec4 offsetSize;
      layout(location = 2) in vec4 tintPiece;
      layout(location = 4) in uvec4 instanceData;
      vec3 emitterPosition(out float pulse, float seconds) {
        vec3 offset = offsetSize.xyz;
        if (tintPiece.w > 0.0) {
          uint piece = uint(tintPiece.w) - 1u;
          Transform marker = GetPieceModelTransform(instanceData.x, piece);
          // Empty script markers may be hidden in the animated model buffer.
          if (marker.trSc.w == 0.0)
            marker = GetStaticPieceModelTransform(instanceData.w, piece);
          offset = ApplyTransform(marker, offset * vec3(1.0, 1.0, -1.0));
        }
        vec3 world = ApplyTransform(GetModelWorldTransform(instanceData.x), offset);
        float phase = float(instanceData.y) * 2.4 + dot(offsetSize.xyz, vec3(0.13, 0.17, 0.11)) + tintPiece.w * 1.7;
        pulse = sin(seconds * 1.8 + phase);
        return world;
      }
    ]]
  shader = gl.CreateShader({
    vertex = emitter .. [[
      uniform float seconds;
      out vec2 uv;
      flat out vec3 tint;
      void main() {
        float pulse;
        vec3 world = emitterPosition(pulse, seconds);
        vec4 center = gl_ModelViewMatrix * vec4(world, 1.0);
        // Keep the halo centered on the source while bringing it above the casing.
        center.xyz -= normalize(center.xyz) * (1.05 * offsetSize.w);
        center.xy += corner * offsetSize.w * (2.15 + 0.10 * pulse);
        gl_Position = gl_ProjectionMatrix * center;
        uv = corner;
        tint = tintPiece.rgb * (1.0 + 0.18 * pulse);
      }
    ]],
    fragment = header .. [[
      in vec2 uv;
      flat in vec3 tint;
      out vec4 fragColor;
      void main() {
        float t = max(0.0, 1.0 - dot(uv, uv));
        // Broad colored halo and a bright center in the same additive pass.
        float halo = t * t;
        float core = halo * halo * halo;
        float hot = core * core;
        fragColor = vec4(tint + 0.30 * hot * hot, 0.24 * halo + 0.60 * hot);
      }
    ]],
  })
  if not shader then
    Spring.Echo("LUPS: EnergyGlow shader failed", gl.GetShaderLog())
    return false
  end
  timer = gl.GetUniformLocation(shader, "seconds")

  -- LuaUI draws the same visible instances into the deferred lighting pass.
  local path = "LuaUI/Widgets/Shaders/deferredLights."
  local fragHeader = engine
  if Platform.glSupportClipSpaceControl then fragHeader = fragHeader .. "#define CLIP_CONTROL\n" end
  lightShader = gl.CreateShader({
    vertex = emitter .. "#define ENERGY_GLOW\n" .. VFS.LoadFile(path .. "vert.glsl"),
    fragment = fragHeader .. "#define ENERGY_GLOW\n" .. VFS.LoadFile(path .. "frag.glsl"),
  })
  if not lightShader then
    Spring.Echo("LUPS: EnergyGlow lighting shader failed", gl.GetShaderLog())
    EnergyGlow.DrawEnergyLights = nil
    return
  end
  lightParams = gl.GetUniformLocation(lightShader, "energyParams")
end

function EnergyGlow.Create(options)
  return setmetatable({
    unit = options.unit, piecenum = options.piecenum, pos = options.pos or origin,
    size = options.size, color = options.color, onActive = options.onActive,
    lightMult = options.lightMult or 1.0,
    layer = options.layer or EnergyGlow.pi.layer, priority = options.priority,
    dieGameFrame = math.huge, noIconDraw = true,
  }, EnergyGlow)
end

function EnergyGlow:Destroy()
  -- The last emitter's group can disappear before the next draw.
  local batch = layers[self.layer]
  if batch then batch.dirty = true end
end

local function rebuild(batch, groups)
  local ids, data, count = batch.ids, batch.data, 0
  for unitID, group in pairs(groups) do
    if group.gpuReady then
      for i = 1, #group do
        local fx = group[i]
        if fx.visible then
          local p, c, n = fx.pos, fx.color, count * stride
          data[n+1], data[n+2], data[n+3], data[n+4] = p[1], p[2], p[3], fx.size
          data[n+5], data[n+6], data[n+7], data[n+8] = c[1], c[2], c[3], fx.piecenum or 0
          data[n+9] = fx.lightMult
          data[n+10], data[n+11], data[n+12], data[n+13] = 0, 0, 0, 0
          count = count + 1
          ids[count] = unitID
        end
      end
    end
  end
  for i = #ids, count+1, -1 do ids[i] = nil end
  batch.count, batch.dirty = count, false
  if count == 0 then return end
  batch:Reserve(count)
  batch.instances:Upload(data, -1, 0, 1, count * stride)
  batch.instances:InstanceDataFromUnitIDs(ids, 4)
end

function EnergyGlow.DrawLayer(groups, layer)
  local batch = layers[layer]
  if not batch then
    batch = Batch.new({-1,-1, 1,-1, 1,1, -1,1}, {0,1,2, 0,2,3}, layout)
    batch.ids, batch.dirty = {}, true
    layers[layer] = batch
  end
  -- Draw flags are refreshed after LuaUI Update. Only upload changed sets.
  for unitID, group in pairs(groups) do
    local flag = group.visible and getDrawFlag(unitID) or 0
    local ready = flag > 0 and flag < 128
    if group.dirty or group.gpuReady ~= ready then
      group.dirty, group.gpuReady, batch.dirty = false, ready, true
    end
  end
  if batch.dirty then rebuild(batch, groups) end
  if batch.count == 0 then return end
  gl.UseShader(shader)
  gl.Uniform(timer, Spring.GetGameSeconds())
  gl.Blending(GL.SRC_ALPHA, GL.ONE)
  batch:Draw()
  gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
  gl.UseShader(0)
end

function EnergyGlow.DrawEnergyLights(effects, depthOnly)
  gl.UseShader(lightShader)
  gl.Uniform(lightParams, Spring.GetGameSeconds(), effects.getGlobalBrightness(), effects.getGlobalRadius(), depthOnly and 1 or 0)
  for _, batch in pairs(layers) do
    if batch.count > 0 and not batch.dirty then batch:Draw() end
  end
end

function EnergyGlow.Finalize()
  if lightShader then gl.DeleteShader(lightShader) end
  for _, batch in pairs(layers) do batch:Delete() end
  if shader then gl.DeleteShader(shader) end
end

return EnergyGlow
