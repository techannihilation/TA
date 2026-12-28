-- CUS owns visibility. Static emitter parameters and Recoil instance IDs
-- share one stream for the world halo and optional deferred lighting.
local EnergyGlow = {defs = {}}
local Batch = VFS.Include("lups/headers/instancebatch.lua")
local batch, sceneDepth
local active, portals = {}, {}
local shader, timer, lightShader, lightParams
local origin = {0, 0, 0}
local layout = {
  {id = 1, name = "offsetSize", size = 4},
  {id = 2, name = "tintPiece", size = 4},
  {id = 3, name = "lightMult", size = 1},
  {id = 4, name = "instanceData", size = 4, type = GL.UNSIGNED_INT},
}
local stride = 13
local maxPartialUploads = 16

function EnergyGlow.Initialize(quaternionDefs)
  for name, emitters in pairs(VFS.Include("LuaRules/Configs/energy_glow.lua")) do
    local ud = UnitDefNames[name]
    if ud then
      for i = 1, #emitters do emitters[i].slots = {} end
      EnergyGlow.defs[ud.id] = emitters
    end
  end
  local header = "#version 430 compatibility\n"
  local engine = header .. gl.GetEngineUniformBufferDef(0) .. "\n" .. gl.GetEngineUniformBufferDef(1) .. "\n"
  local emitter = engine .. quaternionDefs .. [[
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
    Spring.Echo("CUS GL4: EnergyGlow shader failed", gl.GetShaderLog())
    return
  end
  timer = gl.GetUniformLocation(shader, "seconds")

  batch = Batch.new({-1,-1, 1,-1, 1,1, -1,1}, {0,1,2, 0,2,3}, layout)
  batch.ids, batch.emitters, batch.moved = {}, {}, {}

  local path = "LuaUI/Widgets/Shaders/deferredLights."
  local fragHeader = engine
  if Platform.glSupportClipSpaceControl then fragHeader = fragHeader .. "#define CLIP_CONTROL\n" end
  lightShader = gl.CreateShader({
    vertex = emitter .. "#define ENERGY_GLOW\n" .. VFS.LoadFile(path .. "vert.glsl"),
    fragment = fragHeader .. "#define ENERGY_GLOW\n" .. VFS.LoadFile(path .. "frag.glsl"),
  })
  if not lightShader then
    Spring.Echo("CUS GL4: EnergyGlow lighting shader failed", gl.GetShaderLog())
    return
  end
  lightParams = gl.GetUniformLocation(lightShader, "energyParams")
end

-- Each emitter definition maps visible unit IDs to dense slots. Moving
-- the last instance into a hole only invalidates that one destination.
local function setSlot(slot, id, fx)
  fx.slots[id] = slot
  batch.emitters[slot], batch.ids[slot] = fx, id
  local p, c, data, n = fx.pos or origin, fx.color, batch.data, (slot - 1) * stride
  data[n+1], data[n+2], data[n+3], data[n+4] = p[1], p[2], p[3], fx.size
  data[n+5], data[n+6], data[n+7], data[n+8] = c[1], c[2], c[3], fx.piecenum or 0
  data[n+9] = fx.lightMult or 1
  data[n+10], data[n+11], data[n+12], data[n+13] = 0, 0, 0, 0
  local moved = batch.moved
  -- Once a full upload is inevitable, stop queuing individual changes.
  if #moved <= maxPartialUploads then moved[#moved+1] = slot end
end

local function setVisible(id, emitters)
  if active[id] == emitters then return end
  local old = active[id]
  if old then
    for i = 1, #old do
      local fx = old[i]
      local slot = fx.slots[id]
      if slot then
        local last = batch.count
        if slot ~= last then setSlot(slot, batch.ids[last], batch.emitters[last]) end
        batch.emitters[last], batch.ids[last] = nil, nil
        batch.count, fx.slots[id] = last - 1, nil
      end
    end
  end
  active[id] = emitters
  if not emitters then return end
  for i = 1, #emitters do
    local fx = emitters[i]
    if fx.piece and not fx.piecenum then
      local pieces = Spring.GetUnitPieceMap(id)
      fx.piecenum = pieces and pieces[fx.piece]
    end
    if not fx.piece or fx.piecenum then
      batch.count = batch.count + 1
      setSlot(batch.count, id, fx)
    end
  end
end

function EnergyGlow.Remove(id)
  portals[id] = nil
  setVisible(id, nil)
end

function EnergyGlow.Refresh(id, emitters, visible)
  if not batch then return end
  -- The engine also returns nil when the unit is no longer readable.
  if not visible or Spring.GetUnitIsStunned(id) ~= false then
    EnergyGlow.Remove(id)
    return
  end
  if emitters.onActive then
    portals[id] = emitters
    if not Spring.GetUnitIsActive(id) then emitters = nil end
  end
  setVisible(id, emitters)
end

-- Only visible portals have a script-controlled on/off state.
function EnergyGlow.GameFrame()
  for id, emitters in pairs(portals) do
    setVisible(id, Spring.GetUnitIsActive(id) and emitters or nil)
  end
end

local function upload(batch)
  local moved, count = batch.moved, batch.count
  if #moved == 0 then return end
  if count > 0 then
    if batch:Reserve(count) or #moved > maxPartialUploads or #moved * 16 >= count then
      batch.instances:Upload(batch.data, -1, 0, 1, count * stride)
      batch.instances:InstanceDataFromUnitIDs(batch.ids, 4)
    else
      for i = 1, #moved do
        local slot = moved[i]
        if slot <= count then
          batch.instances:Upload(batch.data, -1, slot-1, (slot-1)*stride+1, slot*stride)
          batch.instances:InstanceDataFromUnitIDs(batch.ids[slot], 4, slot-1)
        end
      end
    end
  end
  for i = #moved, 1, -1 do moved[i] = nil end
end

function EnergyGlow.Draw()
  if not batch then return end
  upload(batch)
  if batch.count == 0 then return end
  gl.DepthTest(true)
  gl.DepthMask(false)
  gl.UseShader(shader)
  gl.Uniform(timer, Spring.GetGameSeconds())
  gl.Blending(GL.SRC_ALPHA, GL.ONE)
  batch:Draw()
  gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
  gl.UseShader(0)
  gl.DepthTest(false)
end

local textures = {
  "$model_gbuffer_normtex", "$model_gbuffer_zvaltex",
  "$map_gbuffer_normtex", "$map_gbuffer_zvaltex", "$model_gbuffer_spectex",
}

function EnergyGlow.DrawLights()
  if not lightShader or batch.count == 0 or #batch.moved > 0 then return end
  if not Script.LuaUI("CUSEnergyLights") then return end
  local brightness, radius, distant = Script.LuaUI.CUSEnergyLights(sceneDepth ~= false)
  if not brightness then return end
  if distant then
    -- Reconstruct nearby surfaces from forward depth, including moving units.
    local w, h, x, y = Spring.GetViewGeometry()
    if not sceneDepth then
      sceneDepth = gl.CreateTexture(w, h, {
        format = 0x81A6, -- GL_DEPTH_COMPONENT24
        min_filter = GL.NEAREST, mag_filter = GL.NEAREST,
      }) or false
    end
    if not sceneDepth then return end
    gl.CopyToTexture(sceneDepth, 0, 0, x, y, w, h)
    gl.Texture(3, sceneDepth)
  else
    for i = 1, #textures do gl.Texture(i - 1, textures[i]) end
  end
  gl.Blending(GL.SRC_ALPHA, GL.ONE)
  gl.UseShader(lightShader)
  gl.Uniform(lightParams, Spring.GetGameSeconds(), brightness, radius, distant and 1 or 0)
  batch:Draw()
  gl.UseShader(0)
  gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
  if distant then
    gl.Texture(3, false)
  else
    for i = 1, #textures do gl.Texture(i - 1, false) end
  end
end

function EnergyGlow.ViewResize()
  if sceneDepth then gl.DeleteTexture(sceneDepth) end
  sceneDepth = nil
end

function EnergyGlow.Shutdown()
  EnergyGlow.ViewResize()
  if batch then batch:Delete() end
  if lightShader then gl.DeleteShader(lightShader) end
  if shader then gl.DeleteShader(shader) end
  batch, lightShader, shader = nil, nil, nil
  active, portals, EnergyGlow.defs = {}, {}, {}
end

return EnergyGlow
