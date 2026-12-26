-- Indexed equivalents of DrawPin, DrawSphere and DrawTorus in figures.lua.
-- One mesh for all four sizes. The fourth coordinate identifies the part.
local Batch = VFS.Include("lups/headers/instancebatch.lua")
local LuaShader = VFS.Include("LuaUI/Widgets/Include/LuaShader.lua")
local layout = {
  {id = 2, name = "dimensions", size = 4},
  {id = 3, name = "offsetAxis", size = 4},
  {id = 4, name = "instanceData", size = 4, type = GL.UNSIGNED_INT},
}

local function makeBatch()
  local verts, indices = {}, {}
  local sin, cos, tau = math.sin, math.cos, math.pi * 2
  local function vertex(x,y,z,part,nx,ny,nz)
    local n = #verts
    verts[n+1], verts[n+2], verts[n+3], verts[n+4] = x,y,z,part
    verts[n+5], verts[n+6], verts[n+7] = nx,ny,nz
  end
  local function tri(a,b,c)
    local n = #indices
    indices[n+1], indices[n+2], indices[n+3] = a,b,c
  end
  vertex(0,1,0,0,0,1,0)
  for i = 0,7 do
    local a = i*tau/8
    vertex(sin(a),0,cos(a),0,sin(a),1,cos(a))
    tri(0,1+i,1+(i+1)%8)
  end
  local function ring(base, nextBase, sides)
    for i = 0,sides-1 do
      local j = (i+1)%sides
      tri(nextBase+i,base+i,nextBase+j)
      tri(nextBase+j,base+i,base+j)
    end
  end
  local base = #verts/7
  for i = 0,7 do
    local a = i*tau/14 - math.pi/2
    for j = 0,13 do
      local b = j*tau/14
      local x,y,z = cos(a)*cos(b),sin(a),cos(a)*sin(b)
      vertex(x,y,z,1,x,y,z)
    end
    if i < 7 then ring(base+i*14,base+(i+1)*14,14) end
  end
  base = #verts/7
  for i = 0,15 do
    local a = (i+0.5)*tau/16
    local r = 0.575 - 0.425*cos(a)
    for j = 0,15 do
      local b = j*tau/16
      vertex(r*cos(b),-0.425*sin(a),r*sin(b),2,-cos(a)*cos(b),-sin(a),-cos(a)*sin(b))
    end
    ring(base+i*16,base+((i+1)%16)*16,16)
  end
  return Batch.new(verts,indices,layout,{
    {id = 0, name = "pointPart", size = 4},
    {id = 1, name = "hatNormal", size = 3},
  })
end

local vertexShader = [[
layout(location = 0) in vec4 pointPart;
layout(location = 1) in vec3 hatNormal;
layout(location = 2) in vec4 dimensions; // width, height, pompom radius, head index
layout(location = 3) in vec4 offsetAxis; // offset y,z and tilt axis x,z (y = 1)
layout(location = 4) in uvec4 instanceData;
out vec3 tint;

// Rotate 90 degrees about the original tilt axis, then flip piece-space Z.
vec3 orient(vec3 v, vec3 axis) {
  return (cross(axis, v) + axis * dot(axis, v)) * vec3(1,1,-1);
}

void main() {
  Transform head = GetPieceWorldTransform(instanceData.x, uint(dimensions.w));
  vec3 axis = normalize(vec3(offsetAxis.z, 1, offsetAxis.w));
  bool cone = pointPart.w == 0.0;
  bool ball = pointPart.w == 1.0;
  vec3 scale = cone ? dimensions.xyx : (ball ? dimensions.zzz : dimensions.xxx + vec3(0.3,0.1,0.3));
  vec3 p = pointPart.xyz * scale;
  if (ball) p.y += dimensions.y;
  vec3 offset = vec3(0, offsetAxis.x, -offsetAxis.y);
  vec3 world = ApplyTransform(head, offset + orient(p,axis));
  gl_Position = gl_ModelViewProjectionMatrix * vec4(world,1);

  // Match fixed-function material and inverse-transpose normal scaling.
  vec3 n = RotateByQuaternion(head.quat, orient(hatNormal / scale,axis));
  vec3 albedo = cone ? vec3(1,0.1,0) : vec3(1);
  float diffuse = max(dot(n,sunDir.xyz),0.0);
  tint = albedo * (0.5 * (gl_LightModel.ambient.rgb + sunAmbientModel.rgb) + diffuse * sunDiffuseModel.rgb);
  if (diffuse > 0.0) {
    vec3 halfVector = normalize(sunDir.xyz + gl_ModelViewMatrixInverse[2].xyz);
    tint += sunSpecularMap.rgb * pow(max(dot(n,halfVector),0.0),cone ? 65.0 : 120.0);
  }
  tint = min(tint,vec3(1));
}
]]

return function(class)
  local header = "#version 430 compatibility\n"
  local shader = gl.CreateShader({
    vertex = header .. gl.GetEngineUniformBufferDef(0) .. "\n" .. gl.GetEngineUniformBufferDef(1)
      .. "\n" .. LuaShader.GetQuaternionDefs() .. vertexShader,
    fragment = header .. [[
      in vec3 tint;
      out vec4 fragColor;
      void main() { fragColor = vec4(tint,1); }
    ]],
  })
  if not shader then error(gl.GetShaderLog()) end
  local batch, ids, empty = nil, {}, {}
  local function release()
    if batch then batch:Delete() end
    if shader then gl.DeleteShader(shader) end
    batch, shader = nil, nil
  end

  -- Recoil interpolates animated heads in the transform SSBO. Only membership
  -- changes require new instance data, including reuse of a destroyed unit ID.
  local function rebuild(groups)
    if not batch then batch = makeBatch() end
    local data, count = batch.data, 0
    for id, group in pairs(groups) do
      if group.gpuReady then
        local fx, k = group[1], count * 12
        local s, p, a = fx.size, fx.pos, fx.emitVector
        data[k+1], data[k+2], data[k+3], data[k+4] = s.width, s.height, s.ball, fx.piecenum-1
        data[k+5], data[k+6], data[k+7], data[k+8] = p[2], p[3], a[1], a[3]
        data[k+9], data[k+10], data[k+11], data[k+12] = 0,0,0,0
        count = count+1
        ids[count] = id
      end
    end
    for i = #ids,count+1,-1 do ids[i] = nil end
    batch.count = count
    if count > 0 then
      batch:Reserve(count)
      batch.instances:Upload(data,-1,0,1,count*12)
      batch.instances:InstanceDataFromUnitIDs(ids,4)
    end
    class.batchDirty = false
  end

  local getDrawFlag = Spring.GetUnitDrawFlag
  local function draw(groups)
    -- Recoil refreshes flags after the visibility pass. Icon-only and
    -- hidden units do not receive fresh transforms in the GPU buffer.
    for id, group in pairs(groups) do
      local flag = group.visible and group[1] and getDrawFlag(id) or 0
      local ready = flag > 0 and flag < 128
      if group.gpuReady ~= ready then
        group.gpuReady, class.batchDirty = ready, true
      end
    end
    if class.batchDirty then
      local ok, err = pcall(rebuild,groups)
      if not ok then
        Spring.Echo("LUPS: disabling SantaHat instancing",err)
        class.DrawBatch = nil
        release()
        return groups
      end
    end
    if batch and batch.count > 0 then
      gl.DepthMask(true)
      gl.UseShader(shader)
      batch:Draw()
      gl.UseShader(0)
      gl.DepthMask(false)
    end
    return empty
  end
  return draw, release
end
