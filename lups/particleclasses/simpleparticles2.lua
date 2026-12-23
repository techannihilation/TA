-- $Id: SimpleParticles2.lua 3171 2008-11-06 09:06:29Z det $
-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local SimpleParticles2 = {}
SimpleParticles2.__index = SimpleParticles2

local billShader, releaseBatch, CreateDList
local colormapUniform = {}

local lastTexture = ""

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function SimpleParticles2.GetInfo()
  return {
    name      = "SimpleParticles2",
    backup    = "", --// backup class, if this class doesn't work (old cards,ati's,etc.)
    desc      = "Animated billboard particles with per-emitter color and motion curves.",

    layer     = 0, --// extreme simply z-ordering :x

    --// gfx requirement
    fbo       = false,
    shader    = true,
    rtt       = false,
    ctt       = false,
  }
end

SimpleParticles2.Default = {
  emitVector     = {0,1,0},
  pos            = {0,0,0}, --// start pos
  partpos        = "0,0,0", --// particle relative start pos (can contain lua code!)
  layer          = 0,

  --// visibility check
  los            = true,
  airLos         = true,
  radar          = false,

  onoff          = false;
  count          = 1,
  force          = {0,0,0}, --// global effect force
  forceExp       = 1,
  speed          = 0,
  speedSpread    = 0,
  speedExp       = 1, --// >1 : first decrease slow, then fast;  <1 : decrease fast, then slow
  life           = 0,
  lifeSpread     = 0,
  delaySpread    = 0,
  rotSpeed       = 0,
  rotSpeedSpread = 0,
  rotSpread      = 0,
  rotExp         = 1, --// >1 : first decrease slow, then fast;  <1 : decrease fast, then slow;  <0 : invert x-axis (start large become smaller)
  emitRot        = 0,
  emitRotSpread  = 0,
  size           = 0,
  sizeSpread     = 0,
  sizeGrowth     = 0,
  sizeExp        = 1, --// >1 : first decrease slow, then fast;  <1 : decrease fast, then slow;  <0 : invert x-axis (start large become smaller)
  colormap       = { {0, 0, 0, 0} }, --//max 16 entries
  texture        = '',
  repeatEffect   = false, --can be a number,too
}

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

--// speed ups

local abs  = math.abs
local sqrt = math.sqrt
local rand = math.random
local twopi= 2*math.pi
local cos  = math.cos
local sin  = math.sin
local min  = math.min
local degreeToPI = math.pi/180

local spGetUnitViewPosition = Spring.GetUnitViewPosition
local spIsSphereInView      = Spring.IsSphereInView
local spGetUnitRadius       = Spring.GetUnitRadius
local spGetProjectilePosition = Spring.GetProjectilePosition

local IsPosInLos    = Spring.IsPosInLos
local IsPosInAirLos = Spring.IsPosInAirLos
local IsPosInRadar  = Spring.IsPosInRadar

local glTexture     = gl.Texture 
local glBlending    = gl.Blending
local glUniform     = gl.Uniform
local glCreateList  = gl.CreateList
local glCallList    = gl.CallList
local glUseShader   = gl.UseShader

local GL_QUADS               = GL.QUADS
local GL_ONE                 = GL.ONE
local GL_SRC_ALPHA           = GL.SRC_ALPHA
local GL_ONE_MINUS_SRC_ALPHA = GL.ONE_MINUS_SRC_ALPHA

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

function SimpleParticles2:CreateParticleAttributes(up, right, forward, partpos,n)
  local life, delay, pos, speed, sizeStart,sizeEnd, rotStart,rotEnd;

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
  rotStart  = rand() * self.rotSpread * degreeToPI
  rotEnd    = (self.rotSpeed + rand() * self.rotSpeedSpread) * life * degreeToPI

  if (partpos) then
    local part = { speed=speed, velocity=Vlength(speed), life=life, delay=delay, i=n }
    pos = { ProcessParamCode(partpos, part) }
  else
    pos = nullVector
  end

  return life, delay,
         pos[1],pos[2],pos[3],
         speed[1],speed[2],speed[3],
         sizeStart,sizeEnd,
         rotStart,rotEnd;
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function SimpleParticles2.BeginDraw()
  glUseShader(billShader)
  glBlending(GL_ONE, GL_ONE_MINUS_SRC_ALPHA)
end

function SimpleParticles2.EndDraw()
  glTexture(0,false)
  glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
  glUseShader(0)

  lastTexture=""
end

function SimpleParticles2:Draw()
  if (lastTexture~=self.texture) then
    glTexture(0,self.texture)
    lastTexture=self.texture
  end

  glMultiTexCoord(5, self.frame/200)
  if not self.dlist then self.dlist = glCreateList(CreateDList, self) end
  glCallList(self.dlist)
end


local vertex = [[
      uniform vec4  colormap[16];

      varying vec2 texCoord;

      #ifdef INSTANCED
        layout(location = 0) in vec2 corner;
        layout(location = 1) in vec4 birth;
        layout(location = 2) in vec4 drift;
        layout(location = 3) in vec4 sizeSpin;
        layout(location = 4) in float startFrame;
        layout(location = 5) in uvec4 instanceData;
        uniform float tick;
        uniform vec4 powers;
        uniform vec4 impulse;
        #define iframe ((tick - startFrame) / 200.0)
      #else
        #define corner gl_Vertex.xy
        #define birth gl_MultiTexCoord0
        #define drift gl_MultiTexCoord1
        #define sizeSpin gl_MultiTexCoord2
        #define powers gl_MultiTexCoord3
        #define impulse gl_MultiTexCoord4
        #define iframe gl_MultiTexCoord5.x
      #endif

      void main()
      {
         float lframe = iframe - drift.w;
         float life   = lframe / birth.w; // 0.0 .. 1.0 range!

         if (life<=0.0 || life>1.0) {
           // move dead particles offscreen, this way we don't dump the fragment shader with it
           gl_Position = vec4(-2000.0,-2000.0,-2000.0,-2000.0);
         }else{
           // calc color
           float cpos = life * powers.w;
           int ipos1  = int(cpos);
           int ipos2  = int(min(float(ipos1 + 1),powers.w));
           gl_FrontColor = mix(colormap[ipos1], colormap[ipos2], fract(cpos));

           // calc particle attributes
           vec3 attrib = vec3(1.0) - pow(vec3(1.0 - life), abs(powers.xyz));
           if (powers.y<0.0) attrib.y = 1.0 - attrib.y; // size
           if (powers.z<0.0) attrib.z = 1.0 - attrib.z; // rot
           attrib.yz   = sizeSpin.xy + attrib.yz * sizeSpin.zw;

           // calc vertex position
           vec3 forceV = (1.0 - pow(1.0 - life, abs(impulse.w))) * impulse.xyz;
           vec4 pos4   = vec4(birth.xyz + attrib.x * drift.xyz + forceV, 1.0);
           #ifdef INSTANCED
             pos4 = ApplyTransform(GetModelWorldTransform(instanceData.x), pos4);
           #endif
           gl_Position = gl_ModelViewMatrix * pos4;

           // calc particle rotation
           float alpha     = attrib.z;
           float ca        = cos(alpha);
           float sa        = sin(alpha);
           mat2 rotation   = mat2( ca , -sa, sa, ca );

           // offset vertex from center of the polygon
           gl_Position.xy += rotation * ( (corner - 0.5) * attrib.y );

           // end
           gl_Position  = gl_ProjectionMatrix * gl_Position;
           texCoord     = corner;
         }
       }
    ]]
local fragment = [[
      uniform sampler2D tex0;

      varying vec2 texCoord;

      void main()
      {
        gl_FragColor = texture2D(tex0,texCoord) * gl_Color;
      }
    ]]

function SimpleParticles2:Initialize()
  billShader = gl.CreateShader({vertex = vertex, fragment = fragment, uniformInt = {tex0 = 0}})
  if (billShader==nil) then
    print(PRIO_MAJOR,"LUPS->SimpleParticles2: Critical Shader Error: " ..gl.GetShaderLog())
    return false
  end

  for i=1,16 do
    colormapUniform[i] = gl.GetUniformLocation(billShader,"colormap["..(i-1).."]")
  end
  if widget then
    local build = VFS.Include("lups/headers/simpleparticlebatch.lua")
    SimpleParticles2.DrawBatch, releaseBatch = build(SimpleParticles2, vertex, fragment)
  end
end

function SimpleParticles2:Finalize()
  if releaseBatch then releaseBatch() end
  gl.DeleteShader(billShader)
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function SimpleParticles2:Update(n)
  self.frame  = self.frame + n
end

-- used if repeatEffect=true;
function SimpleParticles2:ReInitialize()
  if self.batchKey then SimpleParticles2.batchDirty = true end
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

  local data = {}
  self.attributes = data
  local posX,posY,posZ = self.pos[1],self.pos[2],self.pos[3]

  local ev         = self.emitVector
  local emitMatrix = CreateEmitMatrix3x3(ev[1],ev[2],ev[3])

  self.maxSpawnRadius = 0
  for i=1,self.count do
    local life,delay, x,y,z, dx,dy,dz, sizeStart,sizeEnd, rotStart,rotEnd = self:CreateParticleAttributes(up,right,forward, partposCode, i-1)
    dx,dy,dz = MultMatrix3x3(emitMatrix,dx,dy,dz)
    local n = #data
    data[n+1], data[n+2], data[n+3], data[n+4] = x+posX, y+posY, z+posZ, life/200
    data[n+5], data[n+6], data[n+7], data[n+8] = dx, dy, dz, delay/200
    data[n+9], data[n+10], data[n+11], data[n+12] = sizeStart, rotStart, sizeEnd, rotEnd
    local spawnDist = x*x + y*y + z*z
    if (spawnDist>self.maxSpawnRadius) then self.maxSpawnRadius=spawnDist end
  end
  self.maxSpawnRadius = sqrt(self.maxSpawnRadius)
end

local function DrawQuads(self)
  glMultiTexCoord(3, self.speedExp, self.sizeExp, self.rotExp, self.ncolors)
  glMultiTexCoord(4, self.force[1], self.force[2], self.force[3], self.forceExp)
  local data = self.attributes
  for i = 1, #data, 12 do
    glMultiTexCoord(0, data[i], data[i+1], data[i+2], data[i+3])
    glMultiTexCoord(1, data[i+4], data[i+5], data[i+6], data[i+7])
    glMultiTexCoord(2, data[i+8], data[i+9], data[i+10], data[i+11])
    glVertex(0,0)
    glVertex(1,0)
    glVertex(1,1)
    glVertex(0,1)
  end
  glMultiTexCoord(2, 0,0,0,1)
  glMultiTexCoord(3, 0,0,0,1)
  glMultiTexCoord(4, 0,0,0,1)
end

function CreateDList(self)
  for i=1,min(self.ncolors+1,16) do
    local color = self.colormap[i]
    glUniform( colormapUniform[i] , color[1], color[2], color[3], color[4] )
  end

  glBeginEnd(GL_QUADS,DrawQuads,self)
end

function SimpleParticles2:CreateParticle()
  self.ncolors = min(#self.colormap, 16) - 1
  InitializeParticles(self)
  if self.DrawBatch and self.unit and not self.worldspace and not self.piecenum then
    local key = {self.texture, self.speedExp, self.sizeExp, self.rotExp, self.forceExp,
                 self.force[1], self.force[2], self.force[3]}
    for i = 1, self.ncolors+1 do key[#key+1] = table.concat(self.colormap[i], ",") end
    self.batchKey = table.concat(key, "|")
  else
    self.dlist = glCreateList(CreateDList, self)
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

function SimpleParticles2:Destroy()
  if self.dlist then gl.DeleteList(self.dlist) end
end

function SimpleParticles2:Visible()
  local radius = self.radius +
                 self.frame*self.sphereGrowth --FIXME: frame is only updated on Update()
  local posX,posY,posZ = self.pos[1],self.pos[2],self.pos[3]
  local losState

  local active = true
  if (self.unit and not self.worldspace) then
    -- Sibling emitters share the owner but can have different offsets and radii.
    local group = self.fxTable
    if group.ownerFrame ~= thisGameFrame or group.ownerTeam ~= LocalAllyTeamID then
      group.ownerFrame, group.ownerTeam = thisGameFrame, LocalAllyTeamID
      group.los = GetUnitLosState(self.unit)
      group.x, group.y, group.z = spGetUnitViewPosition(self.unit)
      group.radius = spGetUnitRadius(self.unit) or 0
    end
    if not group.x then return false end
    losState = group.los
    radius = radius + group.radius
    if self.noIconDraw then
      if not Spring.IsUnitVisible(self.unit, radius, self.noIconDraw) then
        return false
      end
    end
    posX,posY,posZ = posX+group.x,posY+group.y,posZ+group.z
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

  if self.onoff == true then
    local state = Spring.GetUnitStates(self.unit)
    if state ~= nil then -- An unit can die but lups still exist for a moment, avoid crashing
      active = state.active
    end
  end

  return (losState)and(spIsSphereInView(posX,posY,posZ,radius))and(active)
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local MergeTable   = MergeTable
local setmetatable = setmetatable

function SimpleParticles2.Create(Options)
  local newObject = MergeTable(Options, SimpleParticles2.Default)
  setmetatable(newObject,SimpleParticles2)  --// make handle lookup
  newObject:CreateParticle()
  return newObject
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

return SimpleParticles2