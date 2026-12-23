-- $Id: Ribbons.lua 3171 2008-11-06 09:06:29Z det $
-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local Ribbon = {unordered = true}
Ribbon.__index = Ribbon

function Ribbon.GetInfo()
  return {
    name      = "Ribbon",
    backup    = "", --// backup class, if this class doesn't work (old cards,ati's,etc.)
    desc      = "",

    layer     = 1, --// extreme simply z-ordering :x

    --// gfx requirement
    fbo       = false,
    shader    = true,
    rtt       = false,
    ctt       = false,
  }
end

Ribbon.Default = {
  layer = 1,

  life     = math.huge,
  unit     = nil,
  projectile=nil,
  piece    = 0,
  width    = 1,
  size     = 24, --//max 256
  color    = {0.9,0.9,1,1},
  texture  = "bitmaps/GPL/Lups/jet.bmp",
  decayRate = 0.01,

  worldspace = true,
  repeatEffect = true,
  dieGameFrame = math.huge,
  
  isvalid = true,
}

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local spGetUnitDefID         = Spring.GetUnitDefID
local spGetUnitIsDead        = Spring.GetUnitIsDead
local spIsSphereInView       = Spring.IsSphereInView
local spGetUnitVelocity      = Spring.GetUnitVelocity
local spGetUnitPiecePosDir   = Spring.GetUnitPiecePosDir
local spGetProjectilePosition = Spring.GetProjectilePosition
local spGetProjectileVelocity = Spring.GetProjectileVelocity

local Batch = VFS.Include("lups/headers/instancebatch.lua")
local layers = {}
local shader, headLoc, strideLoc, pointsLoc
local historyLayout = {{id = 0, name = "positions"}}
local instanceLayout = {
  {id = 1, name = "width", size = 1},
  {id = 2, name = "tint", size = 4},
}

function Ribbon.Initialize()
  shader = gl.CreateShader({
    vertex = [[#version 430 compatibility
      layout(location=0) in vec2 corner;
      layout(location=1) in float width;
      layout(location=2) in vec4 tint;
      layout(std430, binding=6) readonly buffer History { vec4 samples[]; };
      uniform int head;
      uniform int stride;
      uniform int points;
      out vec2 uv;
      flat out vec4 color;

      vec4 sampleAt(int i) {
        return samples[((head + 1 + i) % points) * stride + gl_InstanceID];
      }

      void main() {
        int i = int(corner.y);
        int delta = i == points-1 ? -1 : 1;
        vec4 pos = gl_ModelViewMatrix * vec4(sampleAt(i).xyz, 1.0);
        vec3 tangent = mat3(gl_ModelViewMatrix) * (sampleAt(i+delta).xyz - sampleAt(i).xyz);
        vec3 right = cross(tangent * float(delta), pos.xyz);
        pos.xyz += right * inversesqrt(max(dot(right,right), 1e-12)) * corner.x * width;
        gl_Position = gl_ProjectionMatrix * pos;
        uv = vec2(0.5 + 0.5*corner.x, corner.y / float(points-1));
        color = vec4(tint.rgb, tint.a * sampleAt(points-1).w);
      }
    ]],
    fragment = [[#version 430 compatibility
      uniform sampler2D ribbonTex;
      in vec2 uv;
      flat in vec4 color;
      void main() {
        gl_FragColor = texture(ribbonTex, uv) * color;
      }
    ]],
    uniformInt = {ribbonTex = 0},
  })
  if not shader then
    Spring.Echo("LUPS Ribbon shader failed", gl.GetShaderLog())
    return false
  end
  headLoc = gl.GetUniformLocation(shader, "head")
  strideLoc = gl.GetUniformLocation(shader, "stride")
  pointsLoc = gl.GetUniformLocation(shader, "points")
end

local function createBatch(fx)
  local vertices, indices = {}, {}
  for i = 0, fx.size-1 do
    local v = i*4
    vertices[v+1], vertices[v+2], vertices[v+3], vertices[v+4] = -1, i, 1, i
    if i > 0 then
      local a, n = i*2, #indices
      indices[n+1], indices[n+2], indices[n+3] = a, a+1, a-1
      indices[n+4], indices[n+5], indices[n+6] = a, a-1, a-2
    end
  end
  local batch = Batch.new(vertices, indices, instanceLayout)
  -- The last visible batch must not keep destroyed emitters alive.
  batch.fx, batch.row = setmetatable({}, {__mode = "v"}), {}
  batch.texture, batch.points = ":c:"..fx.texture, fx.size
  return batch
end

-- One ring row contains one position per trail. The CPU mirror keeps hidden
-- trails current and lets us reseed the GPU when visible slots change.
local function uploadRow(batch, age)
  local row, points = batch.row, batch.points
  for i = 1, batch.count do
    local fx = batch.fx[i]
    local pos = fx.oldPos[(fx.posIdx-1-age) % points + 1]
    local j = (i-1)*4
    row[j+1], row[j+2], row[j+3] = pos[1], pos[2], pos[3]
    row[j+4] = math.min(1, fx.blendfactor)
  end
  local offset = (batch.head-age) % points * batch.capacity
  batch.history:Upload(row, -1, offset, 1, batch.count*4)
end

local function upload(batch)
  if batch:Reserve(batch.count) then
    if batch.history then batch.history:Delete() end
    batch.history = gl.GetVBO(GL.SHADER_STORAGE_BUFFER, true)
    batch.history:Define(batch.points*batch.capacity, historyLayout)
    batch.rebuild = true
  end
  if batch.rebuild then
    local data = batch.data
    for i = 1, batch.count do
      local fx, j = batch.fx[i], (i-1)*5
      local c = fx.color
      data[j+1], data[j+2], data[j+3], data[j+4], data[j+5] = fx.width, c[1], c[2], c[3], c[4]
    end
    batch.instances:Upload(data, -1, 0, 1, batch.count*5)
    batch.head = 0
    for age = 0, batch.points-1 do uploadRow(batch, age) end
    batch.rebuild = false
  elseif batch.frame ~= thisGameFrame then
    batch.head = (batch.head+1) % batch.points
    uploadRow(batch, 0)
  end
  batch.frame = thisGameFrame
end

local function collect(batches, group)
  for _, batch in pairs(batches) do batch.count = 0 end
  for i = 1, #group do
    local fx = group[i]
    if fx.visible then
      local batch = batches[fx.batchKey]
      if not batch then
        batch = createBatch(fx)
        batches[fx.batchKey] = batch
      end
      local slot = batch.count + 1
      if batch.fx[slot] ~= fx or (batch.frame ~= thisGameFrame and batch.frame ~= fx.previousFrame) then
        batch.fx[slot], batch.rebuild = fx, true
      end
      batch.count = slot
    end
  end
  for _, batch in pairs(batches) do
    for i = #batch.fx, batch.count+1, -1 do batch.fx[i] = nil end
    if batch.count > 0 then upload(batch) end
  end
end

function Ribbon.DrawLayer(groups, layer)
  local group = groups[-1]
  if not group or not group.visible then return end
  local batches = layers[layer]
  if not batches then
    batches = {}
    layers[layer] = batches
  end
  if group.dirty or group.uploaded ~= thisGameFrame then
    collect(batches, group)
    group.uploaded, group.dirty = thisGameFrame, false
  end
  gl.UseShader(shader)
  gl.Blending(GL.SRC_ALPHA, GL.ONE)
  for _, batch in pairs(batches) do
    if batch.count > 0 then
      gl.Texture(0, batch.texture)
      gl.UniformInt(headLoc, batch.head)
      gl.UniformInt(strideLoc, batch.capacity)
      gl.UniformInt(pointsLoc, batch.points)
      batch.history:BindBufferRange(6)
      batch:Draw()
      batch.history:UnbindBufferRange(6)
    end
  end
  gl.Texture(0, false)
  gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
  gl.UseShader(0)
end

function Ribbon.Finalize()
  for _, batches in pairs(layers) do
    for _, batch in pairs(batches) do
      if batch.history then batch.history:Delete() end
      batch:Delete()
    end
  end
  if shader then gl.DeleteShader(shader) end
end

function Ribbon:Update(n)
  self.previousFrame, self.tick = self.tick, thisGameFrame
  self.isvalid = (self.unit and spGetUnitIsDead(self.unit) == false) or (self.projectile and Spring.GetProjectileDefID(self.projectile))
  if (self.isvalid) then
    local x,y,z
    if self.unit then
      x, y, z = spGetUnitPiecePosDir(self.unit,self.piecenum)
    elseif self.projectile then
      x,y,z = spGetProjectilePosition(self.projectile)
    end
    if x and y and z then
      self.posIdx = (self.posIdx % self.size)+1
      local pos = self.oldPos[self.posIdx]
      pos[1], pos[2], pos[3] = x, y, z

      local vx,vy,vz
      if self.unit then
	vx, vy, vz = spGetUnitVelocity(self.unit)
      elseif self.projectile then
	vx, vy, vz = spGetProjectileVelocity(self.projectile)
      end
      if vx and vy and vz then
	self.blendfactor = (vx*vx+vy*vy+vz*vz)/30
      end
    end
  else
    local lastIndex = self.posIdx 
    self.posIdx = (self.posIdx % self.size)+1
    local lastPos = self.oldPos[lastIndex]
    local pos = self.oldPos[self.posIdx]
    pos[1], pos[2], pos[3] = lastPos[1], lastPos[2], lastPos[3]
    
    self.blendfactor = self.blendfactor - n * self.decayRate
  end
end


function Ribbon:Visible()
  if self.blendfactor <= 0 then return false end
  if self.noIconDraw then
    if not Spring.IsUnitVisible(self.unit, nil, true) then
      return false
    end
  end
  local pos = self.oldPos[self.posIdx]
  return spIsSphereInView(pos[1],pos[2],pos[3], self.radius)
end


function Ribbon:Valid()
  return self.isvalid or (self.blendfactor>0)
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function Ribbon:ReInitialize()
  self.dieGameFrame = self.dieGameFrame + self.life
end


function Ribbon:CreateParticle()
  self.size = math.min(256, math.max(2, math.floor(self.size)))

  self.posIdx = 1
  self.batchKey = self.texture .. ":" .. self.size
  self.tick = thisGameFrame
  self.blendfactor = 1

  local x,y,z 
  if self.unit then
    x,y,z = spGetUnitPiecePosDir(self.unit,self.piecenum)
  elseif self.projectile then
	x,y,z = spGetProjectilePosition(self.projectile)
  end

  if not x then return false end
  self.oldPos = {}
  for i=1,self.size do
    self.oldPos[i] = {x,y,z}
  end

  local udid  = self.unit and spGetUnitDefID(self.unit)
  local weapon = self.weapon
  local speed = self.speed or (UnitDefs[udid] and UnitDefs[udid].speed) or (weapon and WeaponDefs[weapon] and WeaponDefs[weapon].projectilespeed*30) or 100
  self.radius = (speed/30.0)*self.size

  self.startGameFrame = thisGameFrame
  self.dieGameFrame   = self.startGameFrame + self.life
  return true
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local MergeTable   = MergeTable
local setmetatable = setmetatable

function Ribbon.Create(Options)
  local newObject = MergeTable(Options, Ribbon.Default)
  setmetatable(newObject,Ribbon)  -- make handle lookup
  if newObject:CreateParticle() then return newObject end
end

function Ribbon:Destroy()
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

return Ribbon
