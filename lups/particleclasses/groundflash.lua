-- $Id: Groundflash.lua 3171 2008-11-06 09:06:29Z det $
-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local GroundFlash = {}
GroundFlash.__index = GroundFlash

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function GroundFlash.GetInfo()
  return {
    name      = "GroundFlash",
    backup    = "", --// backup class, if this class doesn't work (old cards,ati's,etc.)
    desc      = "",

    layer     = -32, --// extreme simply z-ordering :x

    --// gfx requirement
    fbo       = false,
    shader    = true,
    rtt       = false,
    ctt       = false,
  }
end

GroundFlash.Default = {
  pos        = {0,0,0}, -- start pos
  layer      = -32,
  worldspace = true,

  life       = 0,

  size       = 0,
  sizeGrowth = 0,
  colormap   = { {0, 0, 0, 0} },

  texture    = 'bitmaps/GPL/Lups/groundring.png',
  repeatEffect = false,
  genmipmap    = true,  -- todo
}

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local Batch = VFS.Include("lups/headers/instancebatch.lua")
local shader
local layers = {}
local layout = {
  {id = 1, name = "bounds", size = 4},
  {id = 2, name = "tint", size = 4},
  {id = 3, name = "tile", size = 2},
}

function GroundFlash.Initialize()
  shader = gl.CreateShader({
    vertex = [[#version 430 compatibility
      layout(location=0) in vec2 corner;
      layout(location=1) in vec4 bounds;
      layout(location=2) in vec4 tint;
      layout(location=3) in vec2 tile;
      uniform sampler2D heights;
      uniform float squareSize;
      out vec2 uv;
      flat out vec4 color;
      void main() {
        vec2 cell = min(corner + tile, bounds.zw);
        vec2 grid = bounds.xy + cell;
        float y = texelFetch(heights, ivec2(grid), 0).r;
        gl_Position = gl_ModelViewProjectionMatrix * vec4(grid.x*squareSize, y, grid.y*squareSize, 1.0);
        uv = cell / bounds.zw;
        color = tint;
      }
    ]],
    fragment = [[#version 430 compatibility
      uniform sampler2D imageTex;
      in vec2 uv;
      flat in vec4 color;
      void main() {
        gl_FragColor = texture(imageTex, uv) * color;
      }
    ]],
    uniformInt = {imageTex = 0, heights = 1},
    uniform = {squareSize = Game.squareSize},
  })
  if not shader then
    Spring.Echo("LUPS GroundFlash shader failed", gl.GetShaderLog())
    return false
  end
end

-- Match the terrain cell diagonal and integer corner coordinates used by
-- DrawGroundQuad. Extra cells on clipped map edges collapse in the shader.
local function gridBatch(side, texture)
  local vertices, indices = {}, {}
  for x = 0, side do
    for z = 0, side do
      vertices[#vertices+1], vertices[#vertices+2] = x, z
      if x < side and z < side then
        local a = x * (side+1) + z
        local b, i = a+side+1, #indices
        indices[i+1], indices[i+2], indices[i+3] = b, a, b+1
        indices[i+4], indices[i+5], indices[i+6] = a, a+1, b+1
      end
    end
  end
  local batch = Batch.new(vertices, indices, layout)
  batch.texture = texture
  return batch
end

local square = Game.squareSize
local maxX, maxZ = Game.mapSizeX / square, Game.mapSizeZ / square
local function cell(pos, limit)
  return math.min(limit, math.max(0, math.floor((pos + 0.5) / square)))
end

-- Large explosions use several tiles of the same mesh. This keeps the mesh
-- cache bounded even for map-sized flashes, without reducing terrain detail.
local function setBounds(fx)
  local x, z, size = fx.pos[1], fx.pos[3], fx.size
  local left, top = cell(x-size, maxX), cell(z-size, maxZ)
  local w, h = cell(x+size, maxX)-left, cell(z+size, maxZ)-top
  fx.left, fx.top, fx.w, fx.h = left, top, w, h
  fx.side = math.min(64, math.ceil(math.max(w,h)/5)*5)
  fx.batchKey = fx.texture .. ":" .. fx.side
end

local function collect(batches, fx)
  if fx.mobile or fx.sizeGrowth ~= 0 then setBounds(fx) end
  if fx.w <= 0 or fx.h <= 0 then return end
  local batch = batches[fx.batchKey]
  if not batch then
    batch = gridBatch(fx.side, fx.texture)
    batches[fx.batchKey] = batch
  end
  local data, c = batch.data, fx.color
  for x = 0, fx.w-1, fx.side do
    for z = 0, fx.h-1, fx.side do
      local i = batch.count*10
      data[i+1], data[i+2], data[i+3], data[i+4] = fx.left, fx.top, fx.w, fx.h
      data[i+5], data[i+6], data[i+7], data[i+8] = c[1], c[2], c[3], c[4]
      data[i+9], data[i+10] = x, z
      batch.count = batch.count + 1
    end
  end
end

function GroundFlash.DrawLayer(groups, layer)
  local batches = layers[layer]
  if not batches then
    batches = {}
    layers[layer] = batches
  end
  local group = groups[-1]
  if not group or not group.visible then return end
  if group.dirty or group.uploaded ~= thisGameFrame then
    for _, batch in pairs(batches) do batch.count = 0 end
    for i = 1, #group do
      if group[i].visible then collect(batches, group[i]) end
    end
    for _, batch in pairs(batches) do
      if batch.count > 0 then
        batch:Reserve(batch.count)
        batch.instances:Upload(batch.data, -1, 0, 1, batch.count*10)
      end
    end
    group.uploaded, group.dirty = thisGameFrame, false
  end
  local started = false
  for _, batch in pairs(batches) do
    if batch.count > 0 then
      if not started then
        gl.PolygonOffset(-5, 0)
        gl.Texture(1, "$heightmap")
        gl.UseShader(shader)
        started = true
      end
      gl.Texture(0, batch.texture)
      batch:Draw()
    end
  end
  if started then
    gl.UseShader(0)
    gl.Texture(1, false)
    gl.Texture(0, false)
    gl.PolygonOffset(false)
  end
end

function GroundFlash.Finalize()
  for _, batches in pairs(layers) do
    for _, batch in pairs(batches) do batch:Delete() end
  end
  if shader then gl.DeleteShader(shader) end
end

function GroundFlash:Update(n)
  if (self.life<1) then
    self.life     = self.life + n*self.life_incr
    self.size     = self.size + n*self.sizeGrowth
    local c = self.color
    c[1],c[2],c[3],c[4] = GetColor(self.colormap,self.life)
  end
  if self.mobile then
    local x,y,z
    if self.unit then
      x,y,z = Spring.GetUnitPosition(self.unit)
    elseif self.projectile then
      x,y,z = Spring.GetProjectilePosition(self.projectile)
    end
    if x then self.pos[1], self.pos[2], self.pos[3] = x, y, z end
  end
end

-- used if repeatEffect=true;
function GroundFlash:ReInitialize()
  self.size     = self.csize
  self.life     = 0
  local c = self.color
  c[1],c[2],c[3],c[4] = GetColor(self.colormap,0)

  self.dieGameFrame = self.dieGameFrame + self.clife
end

function GroundFlash:CreateParticle()
  -- needed for repeat mode
  self.csize  = self.size
  self.clife  = self.life

  if not self.mobile and self.sizeGrowth == 0 then setBounds(self) end
  self.life_incr = 1/self.life
  self.life      = 0
  self.color     = {GetColor(self.colormap,0)}

  self.firstGameFrame = Spring.GetGameFrame()
  self.dieGameFrame   = self.firstGameFrame + self.clife
end

function GroundFlash:Destroy()
  --gl.DeleteTexture(self.texture)
end

function GroundFlash:Visible()
  if (self.unit) then
    return Spring.IsUnitVisible(self.unit, 0, self.noIconDraw)
  end
  local pos   = self.pos
  local radius= self.size*2.5
  return Spring.IsSphereInView(pos[1],pos[2],pos[3],radius)
end

function GroundFlash:Valid()
  if (self.unit) then
    return Spring.GetUnitTeam(self.unit)
  end
  return self:Visible()
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function GroundFlash.Create(Options)
  local newObject = MergeTable(Options, GroundFlash.Default)
  setmetatable(newObject,GroundFlash)  -- make handle lookup
  newObject:CreateParticle()
  return newObject
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

return GroundFlash