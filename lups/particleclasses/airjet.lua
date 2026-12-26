-- $Id: AirJet.lua 3171 2008-11-06 09:06:29Z det $
-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local AirJet = {}
AirJet.__index = AirJet

local jetShader,jitShader
local geometry = {}
local timerUniform, timer2Uniform, refractionUniform

local lastTexture1,lastTexture2

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function AirJet.GetInfo()
  return {
    name      = "AirJet",
    backup    = "", --// backup class, if this class doesn't work (old cards,ati's,etc.)
    desc      = "",

    layer     = 4, --// extreme simply z-ordering :x

    --// gfx requirement
    fbo       = true,
    shader    = true,
    distortion= true,
    jet       = true,
    ms        = -1,
    intel     = -1,
  }
end


AirJet.Default = {
  --// visibility check
  los            = true,
  airLos         = true,
  radar          = false,
  
  layer = 4,
  life  = math.huge,
  repeatEffect  = true,

  emitVector    = {0,0,-1},
  pos           = {0,0,0}, --// not used
  width         = 4,
  length        = 50,
  color         = {0, 0, 0.5},
  distortion    = 0.02,
  jitterWidthScale  = 3,
  jitterLengthScale = 3,
  animSpeed     = 1,

  texture1      = "bitmaps/GPL/Lups/perlin_noise.jpg", --// noise texture
  texture2      = ":c:bitmaps/GPL/Lups/jet.bmp",       --// shape
  texture3      = ":c:bitmaps/GPL/Lups/jet.bmp",       --// jitter shape
}

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------
local spIsUnitVisible = Spring.IsUnitVisible
local spGetUnitRadius = Spring.GetUnitRadius
local spGetGameSeconds = Spring.GetGameSeconds
local glUseShader = gl.UseShader
local glUniform   = gl.Uniform
local glBlending  = gl.Blending
local glTexture   = gl.Texture
local glCallList  = gl.CallList
local GL_ONE_MINUS_SRC_ALPHA = GL.ONE_MINUS_SRC_ALPHA
local GL_SRC_ALPHA           = GL.SRC_ALPHA
local GL_ONE                 = GL.ONE

function AirJet:BeginDraw()
  glUseShader(jetShader)
    glUniform(timerUniform, spGetGameSeconds())
  glBlending(GL_ONE,GL_ONE)
end

function AirJet:EndDraw()
  glUseShader(0)
  glTexture(1,false)
  glTexture(2,false)
  glBlending(GL_SRC_ALPHA,GL_ONE_MINUS_SRC_ALPHA)
  lastTexture1,lastTexture2 = "",""
end

function AirJet:Draw()
  if (lastTexture1~=self.texture1) then
    glTexture(1,self.texture1)
    lastTexture1=self.texture1
  end
  if (lastTexture2~=self.texture2) then
    glTexture(2,self.texture2)
    lastTexture2=self.texture2
  end

  glCallList(self.dList)
end



function AirJet:BeginDrawDistortion()
  glUseShader(jitShader)
    glUniform(timer2Uniform, spGetGameSeconds())
    glUniform(refractionUniform, LupsJetRefraction())
end

function AirJet:EndDrawDistortion()
  glUseShader(0)
  glTexture(1,false)
  glTexture(2,false)
  lastTexture1,lastTexture2 = "",""
end

function AirJet:DrawDistortion()
  if (lastTexture1~=self.texture1) then
    glTexture(1,self.texture1)
    lastTexture1=self.texture1
  end
  if (lastTexture2~=self.texture3) then
    glTexture(2,self.texture3)
    lastTexture2=self.texture3
  end

  glCallList(self.dList)
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

-- used if repeatEffect=true;
function AirJet:ReInitialize()
  self.dieGameFrame = self.dieGameFrame + self.life
end

local colorFragment = [[
      uniform sampler2D noiseMap;
      uniform sampler2D mask;

      varying float distortion;
      varying vec4 texCoords;

      void main(void)
      {
          vec2 displacement = texCoords.pq;

          vec2 txCoord = texCoords.st;
          txCoord.s += (texture2D(noiseMap, displacement * distortion * 20.0).y - 0.5) * 40.0 * distortion;
          txCoord.t +=  texture2D(noiseMap, displacement).x * (1.0-texCoords.t)        * 15.0 * distortion;
          float opac = texture2D(mask,txCoord.st).r;

          gl_FragColor.rgb  = opac * gl_Color.rgb; //color
          gl_FragColor.rgb += pow(opac, 5.0 );     //white flame
          gl_FragColor.a    = opac*1.5;
      }

    ]]

local distortionFragment = [[
      uniform float refractionScale;
      uniform sampler2D noiseMap;
      uniform sampler2D mask;

      varying float distortion;
      varying vec4 texCoords;

      void main(void)
      {
          float opac    = texture2D(mask,texCoords.st).r;
          vec2 noiseVec = (texture2D(noiseMap, texCoords.pq).st - 0.5) * distortion * opac;
          gl_FragColor  = vec4(noiseVec.xy * refractionScale,0.0,gl_FragCoord.z);
      }

    ]]

local releaseBatch

function AirJet.Initialize()

  jetShader = gl.CreateShader({
    vertex = [[
      uniform float timer;

      varying float distortion;
      varying vec4 texCoords;

      const vec4 centerPos = vec4(0.0,0.0,0.0,1.0);

      #define WIDTH  gl_Vertex.x
      #define LENGTH gl_Vertex.y
      #define TEXCOORD gl_Vertex.zw
      // gl_MultiTexCoord0.xy := jitter width/length scale (i.e jitter quad length = gl_vertex.x * gl_MultiTexCoord0.x)
      // gl_MultiTexCoord0.z  := (quad_width) / (quad_length) (used to normalize the texcoord dimensions)
      #define DISTORTION_STRENGTH gl_MultiTexCoord0.w
      #define EMITDIR gl_MultiTexCoord1
      #define COLOR gl_MultiTexCoord2.rgb
      #define ANIMATION_SPEED gl_MultiTexCoord2.w

      void main()
      {
        texCoords.st = TEXCOORD;
        texCoords.pq = TEXCOORD;
        texCoords.q += timer * ANIMATION_SPEED;

        gl_Position = gl_ModelViewMatrix * centerPos ;
        vec3 dir3   = vec3(gl_ModelViewMatrix * EMITDIR) - gl_Position.xyz;
        vec3 v = normalize( dir3 );
        vec3 w = normalize( -vec3(gl_Position) );
        vec3 u = normalize( cross(w,v) );
        gl_Position.xyz += WIDTH*v + LENGTH*u;
        gl_Position      = gl_ProjectionMatrix * gl_Position;

        gl_FrontColor.rgb = COLOR;

        distortion = DISTORTION_STRENGTH;
      }
    ]],
    fragment = colorFragment,
    uniformInt = {
      noiseMap = 1,
      mask = 2,
    },
    uniform = {
      timer = 0,
    }
  })

  if (jetShader == nil) then
    print(PRIO_MAJOR,"LUPS->airjet: (color-)shader error: "..gl.GetShaderLog())
    return false
  end

  jitShader = gl.CreateShader({
    vertex = [[
      uniform float timer;

      varying float distortion;
      varying vec4 texCoords;

      const vec4 centerPos = vec4(0.0,0.0,0.0,1.0);

      #define WIDTH  gl_Vertex.x
      #define LENGTH gl_Vertex.y
      #define TEXCOORD gl_Vertex.zw
      // gl_MultiTexCoord0.xy := jitter width/length scale (i.e jitter quad length = gl_vertex.x * gl_MultiTexCoord0.x)
      // gl_MultiTexCoord0.z  := (quad_width) / (quad_length) (used to normalize the texcoord dimensions)
      #define DISTORTION_STRENGTH gl_MultiTexCoord0.w
      #define EMITDIR gl_MultiTexCoord1
      #define COLOR gl_MultiTexCoord2.rgb
      #define ANIMATION_SPEED gl_MultiTexCoord2.w

      void main()
      {
        texCoords.st  = TEXCOORD;
        texCoords.pq  = TEXCOORD*0.8;
        texCoords.p  *= gl_MultiTexCoord0.z;
        texCoords.pq += 0.2*timer*ANIMATION_SPEED;

        gl_Position = gl_ModelViewMatrix * centerPos;
        vec3 dir3   = vec3(gl_ModelViewMatrix * EMITDIR) - gl_Position.xyz;
        vec3 v = normalize( dir3 );
        vec3 w = normalize( -vec3(gl_Position) );
        vec3 u = normalize( cross(w,v) );
        float length = LENGTH * gl_MultiTexCoord0.x;
        float width  = WIDTH * gl_MultiTexCoord0.y;
        gl_Position.xyz += width*v + length*u;
        gl_Position      = gl_ProjectionMatrix * gl_Position;

        distortion = DISTORTION_STRENGTH;
      }
    ]],
    fragment = distortionFragment,
    uniformInt = {
      noiseMap = 1,
      mask = 2,
    },
    uniform = {
      timer = 0,
    }
  })


  if (jitShader == nil) then
    print(PRIO_MAJOR,"LUPS->airjet: (jitter-)shader error: "..gl.GetShaderLog())
    return false
  end

  timerUniform  = gl.GetUniformLocation(jetShader, 'timer')
  timer2Uniform = gl.GetUniformLocation(jitShader, 'timer')
  refractionUniform = gl.GetUniformLocation(jitShader, 'refractionScale')

  if widget and gl.GetVBO and gl.GetVAO and gl.GetEngineUniformBufferDef and Spring.GetUnitDrawFlag then
    local build = VFS.Include("lups/headers/airjetbatch.lua")
    if build then
      local ok, draw, release = pcall(build, AirJet, geometry, colorFragment, distortionFragment)
      if ok then
        AirJet.DrawBatch, releaseBatch = draw, release
      else
        Spring.Echo("LUPS: failed to initialize AirJet instancing", draw)
      end
    end
  end
end

function AirJet:Finalize()
  if releaseBatch then releaseBatch() end
  for _, shared in pairs(geometry) do gl.DeleteList(shared.list) end
  if (gl.DeleteShader) then
    gl.DeleteShader(jetShader)
    gl.DeleteShader(jitShader)
  end
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local glMultiTexCoord = gl.MultiTexCoord
local glVertex        = gl.Vertex
local glCreateList    = gl.CreateList
local glDeleteList    = gl.DeleteList
local glBeginEnd      = gl.BeginEnd
local GL_QUADS        = GL.QUADS

local function BeginEndDrawList(self)
  local color = self.color
  local ev    = self.emitVector 
  glMultiTexCoord(0,self.jitterWidthScale,self.jitterLengthScale,self.width/self.length,self.distortion)
  glMultiTexCoord(1,ev[1],ev[2],ev[3],1)
  glMultiTexCoord(2,color[1],color[2],color[3],self.animSpeed)

  --// xy = width/length ; zw = texcoord
  local w = self.width
  local l = self.length
  glVertex(-l,-w, 1,0)
  glVertex(0, -w, 1,1)
  glVertex(0,  w, 0,1)
  glVertex(-l, w, 0,0)
end


-- All units using the same emitter definition share one immutable quad.
-- The animated piece matrix is still supplied separately for every draw.
-- Inherit immutable scalar defaults. Keep all vectors and user-supplied
-- options private to each emitter, including partial vector overrides.
setmetatable(AirJet, {__index = AirJet.Default})
local vectors = {color = AirJet.Default.color, emitVector = AirJet.Default.emitVector, pos = AirJet.Default.pos}

function AirJet.Create(options)
  local jet = setmetatable(MergeTable(options, vectors), AirJet)
  local shared = geometry[options]
  if not shared then
    shared = {list = glCreateList(glBeginEnd, GL_QUADS, BeginEndDrawList, jet), users = 0}
    geometry[options] = shared
  end
  shared.users = shared.users + 1
  jet.definition = options
  jet.dList = shared.list
  jet.radius = jet.length + (spGetUnitRadius(jet.unit) or 30)
  jet.dieGameFrame = thisGameFrame + jet.life
  return jet
end

function AirJet:Destroy()
  local shared = geometry[self.definition]
  shared.users = shared.users - 1
  if shared.users == 0 then
    glDeleteList(shared.list)
    geometry[self.definition] = nil
  end
end

function AirJet:Visible()
  -- Every jet on the unit uses a sphere with the same center. A larger
  -- sphere cannot be hidden if a smaller one already passed this frame.
  if not self.noIconDraw then return spIsUnitVisible(self.unit, self.radius) end
  local group, radius = self.fxTable, self.radius
  if radius >= group.visibleRadius then return true end
  if radius <= group.hiddenRadius then return false end
  if spIsUnitVisible(self.unit, radius, true) then
    group.visibleRadius = radius
    return true
  end
  group.hiddenRadius = radius
  return false
end

-- AirJet spheres share the unit center. Cache their extents until an emitter
-- is added or removed. Mixed visibility policies use the per-effect path.
local function GetJetBounds(self, group)
  local first = group[1]
  if not first then return false end
  local inner, outer, priority = first.radius, first.radius, first.priority
  for i = 1, #group do
    local fx = group[i]
    if fx.alwaysVisible or not fx.noIconDraw or fx.onActive ~= first.onActive or fx.Visible ~= self.Visible
        or not fx.piecenum or fx.texture1 ~= self.Default.texture1 or fx.texture2 ~= self.Default.texture2
        or fx.texture3 ~= self.Default.texture3 then
      return false
    end
    if fx.radius < inner then inner = fx.radius end
    if fx.radius > outer then outer = fx.radius end
    if fx.priority > priority then priority = fx.priority end
  end
  return {inner = inner, outer = outer, priority = priority, onActive = first.onActive}
end

function AirJet:GroupVisibility(unitID, group, blocked, quality, isActive)
  local bounds = group.batchState
  if bounds == nil then
    bounds = GetJetBounds(self, group)
    group.batchState = bounds
  end
  if not bounds or quality < bounds.priority then
    if bounds then bounds.visible, bounds.partial = nil, nil end
    group.visibleRadius, group.hiddenRadius = math.huge, -1
    return nil
  end

  local visible, known = false, false
  if blocked or (bounds.onActive and not isActive(unitID)) then
    visible = false
  elseif bounds.inner == bounds.outer then
    -- The common case (one nozzle or several equal-length nozzles).
    local inView = spIsUnitVisible(unitID, bounds.inner, true)
    visible, known = inView or false, inView ~= nil
  else
    -- Recheck LOS, icon state and the camera every update. Start with the
    -- sphere that can confirm the previous result in one engine call.
    local shown, hidden
    if bounds.partial then
      -- The per-effect pass found adjacent radii on either side of the
      -- view edge. If neither crossed it the individual flags still match.
      if spIsUnitVisible(unitID, group.visibleRadius, true) then
        if not spIsUnitVisible(unitID, group.hiddenRadius, true) then return true end
        shown = group.hiddenRadius
      else
        hidden = group.visibleRadius
      end
    else
      local radius = bounds.visible == false and bounds.outer or bounds.inner
      if spIsUnitVisible(unitID, radius, true) then shown = radius else hidden = radius end
    end

    if shown then
      if shown ~= bounds.inner and not spIsUnitVisible(unitID, bounds.inner, true) then
        hidden = bounds.inner
      end
    elseif hidden ~= bounds.outer and spIsUnitVisible(unitID, bounds.outer, true) then
      shown = bounds.outer
    end
    if shown and hidden then
      group.visibleRadius, group.hiddenRadius = shown, hidden
      bounds.visible, bounds.partial = nil, true
      return nil
    end
    visible = shown ~= nil
  end

  if bounds.visible ~= visible then
    self.batchChanges[unitID] = true
    for i = 1, #group do group[i].visible = visible end
    bounds.visible, bounds.partial = visible, nil
  end
  return visible, known
end

return AirJet
