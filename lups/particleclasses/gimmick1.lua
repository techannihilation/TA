-- $Id: gimmick1.lua 3171 2008-11-06 09:06:29Z det $
local SantaHat = {}
SantaHat.__index = SantaHat

function SantaHat.GetInfo()
  return {
    name      = "SantaHat",
    desc      = "Seasonal commander hat",
    layer     = -24,
    fbo       = false,
    shader    = false,
    rtt       = false,
    ctt       = false,
  }
end

-- All factions share the same four meshes. Build a size only when it is used.
local sizes = {
  {width = 3,   height = 7,  ball = 0.9},
  {width = 3.5, height = 8,  ball = 1.15},
  {width = 4,   height = 9,  ball = 1.3},
  {width = 6,   height = 14, ball = 1.6},
}

local function makeHat(size)
  gl.Material({
    ambient = {0.5, 0.05, 0, 1}, diffuse = {1, 0.1, 0, 1},
    specular = {1, 1, 1, 1}, shininess = 65,
  })
  gl.PushMatrix()
  gl.Scale(size.width, size.height, size.width)
  DrawPin(1, 1, 8)
  gl.PopMatrix()

  gl.Color(1, 1, 1, 1)
  gl.Material({
    ambient = {0.5, 0.5, 0.5, 1}, diffuse = {1, 1, 1, 1},
    specular = {1, 1, 1, 1}, shininess = 120,
  })
  gl.PushMatrix()
  gl.Translate(0, size.height, 0)
  gl.Scale(size.ball, size.ball, size.ball)
  DrawSphere(0, 0, 0, 1, 14)
  gl.PopMatrix()

  gl.Scale(size.width + 0.3, size.width + 0.1, size.width + 0.3)
  DrawTorus(1, 0.15, 16, 16)
end

-- Cache the camera projection once per draw frame, only for visible models.
local frame, cx, cy, cz, dx, dy, dz, depthPerElmo
local minPixels = 5
function SantaHat:Visible()
  local unit = self.unit
  if not Spring.IsUnitVisible(unit, nil, true) then return false end
  local current = Spring.GetDrawFrame()
  if current ~= frame then
    frame = current
    cx, cy, cz = Spring.GetCameraPosition()
    dx, dy, dz = Spring.GetCameraDirection()
    local _, height = Spring.GetViewGeometry()
    local fov = Spring.GetCameraFOV()
    depthPerElmo = height / (2 * math.tan(math.rad(fov) * 0.5) * minPixels)
  end
  local x, y, z = Spring.GetUnitViewPosition(unit, true)
  if not x then return false end
  local depth = (x-cx)*dx + (y-cy)*dy + (z-cz)*dz
  -- LuaRules has full read access. Check actual player LOS as well as
  -- models hidden by teleportation or a closed transport.
  return depth > 0 and depth <= self.height * depthPerElmo
    and GetUnitLosState(unit) and not Spring.GetUnitNoDraw(unit)
end

function SantaHat:BeginDraw()
  gl.DepthMask(true)
  gl.Lighting(true)
  gl.Light(0, true )
  gl.Light(0, GL.POSITION, gl.GetSun() )
  gl.Light(0, GL.AMBIENT, gl.GetSun("ambient","unit") )
  gl.Light(0, GL.DIFFUSE, gl.GetSun("diffuse","unit") )
  gl.Light(0, GL.SPECULAR, gl.GetSun("specular") )
end

function SantaHat:EndDraw()
  gl.DepthMask(false)
  gl.Lighting(false)
  gl.Light(0, false )
end

function SantaHat:Draw()
  -- LUPS already pushed the animated head matrix for this effect.
  local pos, axis = self.pos, self.emitVector
  gl.Translate(pos[1], pos[2], pos[3])
  gl.Rotate(90, axis[1], axis[2], axis[3])
  local size = self.size
  if not size.mesh then size.mesh = gl.CreateList(makeHat, size) end
  gl.CallList(size.mesh)
end

-- Initialize lazily so other seasons and the LuaUI LUPS copy cost nothing.
local attempted, releaseBatch
local function startBatch()
  local build = VFS.Include("lups/headers/hatbatch.lua")
  return build(SantaHat)
end

function SantaHat.Create(options)
  if not attempted then
    attempted = true
    if gl.GetVBO and gl.GetVAO and gl.GetEngineUniformBufferDef and Spring.GetUnitDrawFlag then
      local ok, draw, release = pcall(startBatch)
      if ok then
        SantaHat.DrawBatch, releaseBatch = draw, release
      else
        Spring.Echo("LUPS: SantaHat falling back to display lists", draw)
      end
    end
  end
  local size = sizes[options.level]
  return setmetatable({
    unit = options.unit, piecenum = options.piecenum, pos = options.pos,
    emitVector = options.emitVector, priority = options.priority,
    layer = -24, dieGameFrame = math.huge, size = size,
    height = size.height + size.ball,
  }, SantaHat)
end

function SantaHat:Destroy()
  -- Meshes are shared until LUPS shuts down.
end

function SantaHat.Finalize()
  if releaseBatch then releaseBatch() end
  for _, size in ipairs(sizes) do
    if size.mesh then gl.DeleteList(size.mesh) end
    size.mesh = nil
  end
end

return SantaHat
