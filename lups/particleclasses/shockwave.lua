-- $Id: ShockWave.lua 3171 2008-11-06 09:06:29Z det $
-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local ShockWave = {}
ShockWave.__index = ShockWave

local warpShader
local dlist

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function ShockWave.GetInfo()
  return {
    name      = "ShockWave",
    backup    = "", --// backup class, if this class doesn't work (old cards,ati's,etc.)
    desc      = "",

    layer     = 1, --// extreme simply z-ordering :x

    --// gfx requirement
    fbo       = true,
    shader    = true,
    distortion= true,
    intel     = 0,
  }
end

ShockWave.Default = {
  layer = 1,
  worldspace = true,

  life   = 23,
  pos    = {0,0,0},

  repeatEffect = false,
  dieGameFrame = math.huge
}

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

local glUseShader = gl.UseShader
local glCallList  = gl.CallList
local glMultiTexCoord = gl.MultiTexCoord

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

function ShockWave:BeginDrawDistortion()
  glUseShader(warpShader)
end

function ShockWave:EndDrawDistortion()
  glUseShader(0)
end


function ShockWave:DrawDistortion()
  local pos = self.pos
  glMultiTexCoord(0, pos[1], pos[2], pos[3], 1)
  glMultiTexCoord(1, self.radius, (thisGameFrame + frameOffset - self.startGameFrame) / self.life)
  glCallList(dlist)
end

function ShockWave.Initialize()
  warpShader = gl.CreateShader({
    vertex = [[
      varying vec2 uv;
      varying vec2 shift;
      varying float strength;

      void main() {
        uv = gl_Vertex.xy;
        // Reach the damage boundary while still visible, then fade in place.
        float age = clamp(gl_MultiTexCoord1.y, 0.0, 1.0);
        float remaining = max(0.0, 1.0 - age * 1.5);
        float radius = gl_MultiTexCoord1.x * (1.0 - remaining * remaining);
        strength = 1.0 - age * age * age;
        // Match the horizontal AoE circle even when the camera is tilted.
        vec4 center = gl_ModelViewProjectionMatrix * gl_MultiTexCoord0;
        vec4 delta = gl_ModelViewProjectionMatrix * vec4(uv.x * radius, 0.0, uv.y * radius, 0.0);
        float invDepth = 1.0 / max(center.w, 1.0);
        shift = (delta.xy - center.xy * (delta.w * invDepth)) * (0.5 * min(invDepth, 0.25 / max(radius, 1.0)));

        // Bias depth towards the camera without moving the projected edge.
        gl_Position = center + delta;
        gl_Position.z += gl_ProjectionMatrix[3][2] * min(0.1 * radius * invDepth, 0.5);
      }
    ]],
    fragment = [[
      varying vec2 uv;
      varying vec2 shift;
      varying float strength;

      void main() {
        float dist = length(uv);
        if (dist >= 1.0 || dist <= 0.36) discard;

        // Refraction only: push the image out at the pressure front,
        // then pull it back slightly in the rarefaction behind it.
        float rebound = smoothstep(0.36, 0.62, dist);
        float front = smoothstep(0.56, 0.93, dist);
        float pressure = (0.075 * rebound - 0.315 * front) * (1.0 - smoothstep(0.93, 1.0, dist));
        gl_FragColor = vec4(shift * (pressure * strength), 0.0, 1.0);
      }
    ]],
  })

  if (warpShader == nil) then
    print(PRIO_MAJOR,"LUPS->ShockWave: critical shader error: "..gl.GetShaderLog())
    return false
  end

  dlist = gl.CreateList(gl.BeginEnd,GL.QUADS,function()
    gl.Vertex(-1,1)
    gl.Vertex(1,1)
    gl.Vertex(1,-1)
    gl.Vertex(-1,-1)
  end)
end

function ShockWave.Finalize()
  if warpShader then gl.DeleteShader(warpShader) end
  if dlist then gl.DeleteList(dlist) end
end

function ShockWave:ReInitialize()
  self.startGameFrame = thisGameFrame
  self.dieGameFrame = self.startGameFrame + self.life
end

function ShockWave.Create(Options)
  if not Options.radius or Options.radius <= 0 then return end
  local newObject = MergeTable(Options, ShockWave.Default)
  setmetatable(newObject,ShockWave)  -- make handle lookup
  newObject:ReInitialize()
  return newObject
end

function ShockWave:Destroy()
end

-----------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------

return ShockWave