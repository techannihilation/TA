-- $Id: JitterParticles2.lua 3171 2008-11-06 09:06:29Z det $
-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

-- Additive distortion vectors can be swap-removed without sorting.
local JitterParticles2 = {unordered = true}
JitterParticles2.__index = JitterParticles2

local billShader
local releaseBatch

local lastTexture = ""

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function JitterParticles2.GetInfo()
  return {
    name      = "JitterParticles2",
    backup    = "", --// backup class, if this class doesn't work (old cards,ati's,etc.)
    desc      = "This is a simialr class to JitterParticles, just that it is 100% implemented with shaders, todo so it miss the Airdrag tags and added new Exp tags.",

    layer     = 0, --// extreme simply z-ordering :x

    --// gfx requirement
    fbo       = false,
    shader    = true,
    distortion= true,
    rtt       = false,
    ctt       = false,
  }
end

JitterParticles2.Default = {
  pos            = {0,0,0}, --// start pos
  partpos        = "0,0,0", --// particle relative start pos (can contain lua code!)
  layer          = 0,

  --// visibility check
  los            = true,
  airLos         = true,
  radar          = false,

  count          = 1,

  life           = 0,
  lifeSpread     = 0,
  delaySpread    = 0,

  emitVector     = {0,1,0},
  emitRot        = 0,
  emitRotSpread  = 0,

  force          = {0,0,0}, --// global effect force
  forceExp       = 1,

  speed          = 0,
  speedSpread    = 0,
  speedExp       = 1, --// >1 : first decrease slow, then fast;  <1 : decrease fast, then slow

  size           = 0,
  sizeSpread     = 0,
  sizeGrowth     = 0,
  sizeExp        = 1, --// >1 : first decrease slow, then fast;  <1 : decrease fast, then slow;  <0 : invert x-axis (start large become smaller)

  texture        = 'bitmaps/GPL/Lups/mynoise.png',

  strength       = 1, --// distortion strength
  scale          = 1, --// scales the distortion texture
  animSpeed      = 1, --// speed of the distortion
  heat           = 0, --// brighten distorted regions by "length(distortionVec)*heat"

  repeatEffect   = false, --can be a number,too
}

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

--// speed ups

local abs   = math.abs
local sqrt  = math.sqrt
local rand  = math.random
local twopi = 2 * math.pi
local cos   = math.cos
local sin   = math.sin
local floor = math.floor
local degreeToPI = math.pi/180

local spGetUnitViewPosition = Spring.GetUnitViewPosition
local spIsSphereInView      = Spring.IsSphereInView
local spGetUnitRadius       = Spring.GetUnitRadius
local spGetProjectilePosition = Spring.GetProjectilePosition

local IsPosInLos    = Spring.IsPosInLos
local IsPosInAirLos = Spring.IsPosInAirLos
local IsPosInRadar  = Spring.IsPosInRadar

local glTexture     = gl.Texture 
local glCreateList  = gl.CreateList
local glCallList    = gl.CallList
local glUseShader   = gl.UseShader

local GL_QUADS               = GL.QUADS

local glBeginEnd     = gl.BeginEnd
local glMultiTexCoord= gl.MultiTexCoord
local glVertex       = gl.Vertex

local ProcessParamCode = ProcessParamCode
local ParseParamString = ParseParamString
local Vmul    = Vmul
local Vlength = Vlength

local nullVector = {0,0,0}

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function JitterParticles2:CreateParticleAttributes(up, right, forward, partpos,n)
  local life, delay, pos, speed, sizeStart,sizeEnd

  local az = rand()*twopi;
  local ay = (self.emitRot + rand() * self.emitRotSpread) * degreeToPI;

  local a,b,c = cos(ay),  cos(az)*sin(ay),  sin(az)*sin(ay)

  speed = {
    up[1]*a - right[1]*b + forward[1]*c,
    up[2]*a - right[2]*b + forward[2]*c,
    up[3]*a - right[3]*b + forward[3]*c}

  life      = self.life + rand() * self.lifeSpread
  speed     = Vmul( speed,( self.speed + rand() * self.speedSpread) * life)
  delay     = rand() * self.delaySpread

  sizeStart = self.size + rand() * self.sizeSpread
  sizeEnd   = sizeStart + self.sizeGrowth * life

  if self.sourceVelocity then
    local v = self.sourceVelocity
    pos = {v[1]*delay, v[2]*delay, v[3]*delay}
  elseif (partpos) then
    local part = { speed=speed, velocity=Vlength(speed), life=life, delay=delay, i=n }
    pos = { ProcessParamCode(partpos, part) }
  else
    pos = nullVector
  end

  return life, delay,
         pos[1],pos[2],pos[3],
         speed[1],speed[2],speed[3],
         sizeStart,sizeEnd;
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------
local time

function JitterParticles2.BeginDrawDistortion()
  glUseShader(billShader)
  time = Spring.GetGameFrame()*0.01
end

function JitterParticles2.EndDrawDistortion()
  glTexture(0,false)
  glUseShader(0)

  lastTexture=""
end

function JitterParticles2:DrawDistortion()
  if (lastTexture~=self.texture) then
    glTexture(0,self.texture)
    lastTexture=self.texture
  end

  glMultiTexCoord(5, self.frame, time)
  glCallList(self.dlist)
end


local vertex = [[
      #ifdef INSTANCED
        layout(location=0) in vec2 corner;
        layout(location=1) in vec4 birth;
        layout(location=2) in vec4 drift;
        layout(location=3) in vec4 shape;
        layout(location=4) in vec4 impulse;
        layout(location=5) in vec4 params;
        layout(location=6) in float brightness;
        uniform float tick;
        #define elapsed (tick - drift.w)
        #define seconds (tick * 0.01)
      #else
        #define corner gl_Vertex.xy
        #define birth gl_MultiTexCoord0
        #define drift gl_MultiTexCoord1
        #define shape gl_MultiTexCoord2
        #define impulse gl_MultiTexCoord4
        #define params gl_MultiTexCoord3
        #define brightness gl_MultiTexCoord6.x
        #define elapsed (gl_MultiTexCoord5.x - drift.w)
        #define seconds gl_MultiTexCoord5.y
      #endif

      varying float strength;
      varying float heat;
      varying vec4  texCoords;

      void main()
      {
         float life = elapsed / birth.w; // 0.0 .. 1.0 range!

         if (life<=0.0 || life>1.0) {
           // move dead particles offscreen, this way we don't dump the fragment shader with it
           gl_Position = vec4(-2000.0,-2000.0,-2000.0,-2000.0);
         }else{
           // calc particle attributes
           vec2 attrib = vec2(1.0) - pow(vec2(1.0 - life), abs(params.xy));
           if (params.y<0.0) attrib.y = 1.0 - attrib.y; // size
           attrib.y   = shape.x + attrib.y * shape.y;

           // calc vertex position
           vec3 forceV     = (1.0 - pow(1.0 - life, abs(impulse.w))) * impulse.xyz;
           vec4 pos4       = vec4(birth.xyz + attrib.x * drift.xyz + forceV, 1.0);
           gl_Position     = gl_ModelViewMatrix * pos4;

           // offset vertex from center of the polygon
           gl_Position.xy += (corner - 0.5) * attrib.y;

           // final position
           gl_Position     = gl_ProjectionMatrix * gl_Position;

           // calc some stuff used by the fragment shader
           texCoords.st  = (corner + shape.zw * seconds) * params.w;
           strength      = (1.0 - life) * params.z;
           heat          = brightness * 0.01 / max(abs(params.z), 1e-8);
           texCoords.pq  = (corner - 0.5) * 2.0;
         }
       }
    ]]
local fragment = [[
      uniform sampler2D noiseMap;

      varying float strength;
      varying float heat;
      varying vec4  texCoords;

      void main()
      {
         vec2 noiseVec;
         vec4 noise = texture2D(noiseMap, texCoords.st);
         noiseVec = (noise.xy - 0.50) * strength;

         noiseVec *= (1.0 - smoothstep(0.0, 1.0, dot(texCoords.pq,texCoords.pq))); // smooth dot (FIXME: use a mask texture instead?)

         gl_FragColor = vec4(noiseVec,length(noiseVec)*heat,gl_FragCoord.z);
      }
    ]]

function JitterParticles2:Initialize()
  billShader = gl.CreateShader({vertex=vertex, fragment=fragment, uniformInt={noiseMap=0}})

  if (billShader==nil) then
    print(PRIO_MAJOR,"LUPS->JitterParticles2: Critical Shader Error: " ..gl.GetShaderLog())
    return false
  end
  if gl.GetVBO and gl.GetVAO then
    local build = VFS.Include("lups/headers/jitterbatch.lua")
    JitterParticles2.DrawBatch, releaseBatch = build(JitterParticles2, vertex, fragment)
  end
end

function JitterParticles2:Finalize()
  if releaseBatch then releaseBatch() end
  gl.DeleteShader(billShader)
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function JitterParticles2:Update(n)
  self.frame  = self.frame + n
end

-- used if repeatEffect=true;
function JitterParticles2:ReInitialize()
  if self.uploaded then
    self.uploaded.reset = true
    JitterParticles2.batchDirty = true
  end
  self.frame = 0
  self.dieGameFrame = self.dieGameFrame + self.life + self.lifeSpread + self.delaySpread
end

local function InitializeParticles(self)
  -- calc base of the emitvector system
  local up      = self.emitVector;
  local right   = Vcross( up, {up[2],up[3],-up[1]} );
  local forward = Vcross( up, right );

  local partposCode
  if (self.partpos ~= "0,0,0") then
    partposCode = ParseParamString(self.partpos)
  end

  self.force = Vmul(self.force,self.life + self.lifeSpread)

  local ev         = self.emitVector
  local emitMatrix = CreateEmitMatrix3x3(ev[1],ev[2],ev[3])

  local data, pos = {}, self.pos
  self.maxSpawnRadius = 0
  for i=1,self.count do
    local life, delay, x,y,z, dx,dy,dz, sizeStart,sizeEnd = self:CreateParticleAttributes(up,right,forward,partposCode,i-1)
    dx,dy,dz = MultMatrix3x3(emitMatrix,dx,dy,dz)
    local n = (i-1)*12
    data[n+1], data[n+2], data[n+3], data[n+4] = x+pos[1], y+pos[2], z+pos[3], life
    data[n+5], data[n+6], data[n+7], data[n+8] = dx, dy, dz, delay
    data[n+9], data[n+10] = sizeStart, sizeEnd
    data[n+11] = floor((rand()-0.5)*2) * self.animSpeed
    data[n+12] = floor((rand()-0.5)*2) * self.animSpeed
    self.maxSpawnRadius = math.max(self.maxSpawnRadius, x*x + y*y + z*z)
  end
  self.maxSpawnRadius = sqrt(self.maxSpawnRadius)
  self.attributes = data
end

-- Retain the matrix-based path for piece/projectile attachments and older GPUs.
local function drawQuads(self)
  glMultiTexCoord(3, self.speedExp, self.sizeExp, self.strength*0.01, self.scale)
  glMultiTexCoord(4, self.force[1], self.force[2], self.force[3], self.forceExp)
  glMultiTexCoord(6, self.heat, 0, 0, 0)
  local a = self.attributes
  for i = 1, #a, 12 do
    glMultiTexCoord(0, a[i], a[i+1], a[i+2], a[i+3])
    glMultiTexCoord(1, a[i+4], a[i+5], a[i+6], a[i+7])
    glMultiTexCoord(2, a[i+8], a[i+9], a[i+10], a[i+11])
    glVertex(0,0)
    glVertex(1,0)
    glVertex(1,1)
    glVertex(0,1)
  end
  for i = 2, 6 do glMultiTexCoord(i, 0,0,0,1) end
end

function JitterParticles2:CreateParticle()
  InitializeParticles(self)
  if not self.DrawBatch or (not self.worldspace and (self.unit or self.projectile)) then
    self.dlist = glCreateList(glBeginEnd, GL_QUADS, drawQuads, self)
    self.attributes = nil
  end

  self.frame = 0
  self.firstGameFrame = thisGameFrame
  self.dieGameFrame   = self.firstGameFrame + self.life + self.lifeSpread + self.delaySpread

  --// visibility check vars
  self.radius        = self.size + self.sizeSpread + self.maxSpawnRadius + 100
  self.maxSpeed      = self.speed + abs(self.speedSpread)
  self.forceStrength = Vlength(self.force)
  self.sphereGrowth  = self.forceStrength + self.sizeGrowth + self.maxSpeed
end

function JitterParticles2:Destroy()
  if self.dlist then gl.DeleteList(self.dlist) end
  if self.uploaded and thisGameFrame < self.dieGameFrame then self.uploaded.reset = true end
end

function JitterParticles2:Visible()
  local radius = self.radius +
                 self.frame*self.sphereGrowth --FIXME: frame is only updated on Update()
  local posX,posY,posZ = self.pos[1],self.pos[2],self.pos[3]
  local losState
  if (self.unit and not self.worldspace) then
    local ux,uy,uz = spGetUnitViewPosition(self.unit)
    if not ux then
      return false
    end
    radius = radius + (spGetUnitRadius(self.unit) or 0)
    if self.noIconDraw then
      if not Spring.IsUnitVisible(self.unit, radius, self.noIconDraw) then
        return false
      end
    end
    posX,posY,posZ = posX+ux,posY+uy,posZ+uz
    losState = GetUnitLosState(self.unit)
  elseif (self.projectile and not self.worldspace) then
    local px,py,pz = spGetProjectilePosition(self.projectile)
    if not px then return false end
    posX,posY,posZ = posX+px,posY+py,posZ+pz
  end
  if (losState==nil) then
    if (self.radar) then
      losState = IsPosInRadar(posX,posY,posZ)
    end
    if ((not losState) and self.airLos) then
      losState = IsPosInAirLos(posX,posY,posZ)
    end
    if ((not losState) and self.los) then
      losState = IsPosInLos(posX,posY,posZ)
    end
  end
  return (losState)and(spIsSphereInView(posX,posY,posZ,radius))
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

-- Defaults are read-only. InitializeParticles replaces force with a scaled copy.
setmetatable(JitterParticles2, {__index = JitterParticles2.Default})
local CopyTable    = CopyTable
local setmetatable = setmetatable

function JitterParticles2.Create(Options)
  local newObject = {}
  CopyTable(newObject, Options)
  setmetatable(newObject,JitterParticles2)  --// make handle lookup
  newObject:CreateParticle()
  return newObject
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

return JitterParticles2