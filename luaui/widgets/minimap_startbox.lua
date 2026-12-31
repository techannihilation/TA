--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    minimap_startbox.lua
--  brief:   shows the startboxes in the minimap
--  author:  Dave Rodgers
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "Start Boxes",
    desc      = "Displays Start Boxes and Start Points",
    author    = "trepan, jK",
    date      = "2007-2009",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

if Game.startPosType ~= 2 or Spring.GetGameFrame() > 0 then return false end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local teamInfo = VFS.Include("LuaUI/Widgets/Include/MatchTeam.lua")
local fog = Spring.GetModOptions().mo_fogofwar
local msx, msz = Game.mapSizeX, Game.mapSizeZ
local teams = {}
local startTimer = Spring.GetTimer()
local fontSize
local xformList, coneList, startboxDListStencil, startboxDListColor
local rotation

function widget:ViewResize(w,h)
  fontSize = math.max(12, 10 * ui.Scale(w,h))
end

local function DrawMyBox(minX,minY,minZ, maxX,maxY,maxZ)
  gl.BeginEnd(GL.QUADS, function()
    --// top
    gl.Vertex(minX, maxY, minZ);
    gl.Vertex(maxX, maxY, minZ);
    gl.Vertex(maxX, maxY, maxZ);
    gl.Vertex(minX, maxY, maxZ);
    --// bottom
    gl.Vertex(minX, minY, minZ);
    gl.Vertex(minX, minY, maxZ);
    gl.Vertex(maxX, minY, maxZ);
    gl.Vertex(maxX, minY, minZ);
  end);
  gl.BeginEnd(GL.QUAD_STRIP, function()
    --// sides
    gl.Vertex(minX, minY, minZ);
    gl.Vertex(minX, maxY, minZ);
    gl.Vertex(minX, minY, maxZ);
    gl.Vertex(minX, maxY, maxZ);
    gl.Vertex(maxX, minY, maxZ);
    gl.Vertex(maxX, maxY, maxZ);
    gl.Vertex(maxX, minY, minZ);
    gl.Vertex(maxX, maxY, minZ);
    gl.Vertex(minX, minY, minZ);
    gl.Vertex(minX, maxY, minZ);
  end);
end

-- The minimap and world use the same fixed deployment zones.
local function restricted()
  if not fog then return false end
  local spec, full = Spring.GetSpectatingState()
  return not (spec and full)
end

local function drawZones(mode)
  local minY,maxY = Spring.GetGroundExtremes()
  for _,at in ipairs(Spring.GetAllyTeamList()) do
    local xn, zn, xp, zp = Spring.GetAllyTeamStartBox(at)
    local own = at == Spring.GetMyAllyTeamID()
    if xn and (own or not restricted()) and (xn > 0 or zn > 0 or xp < msx or zp < msz) then
      local r, g = own and 0 or 1, own and 1 or 0
      if mode == "minimap" then
        gl.Color(r,g,0,0.10)
        gl.Rect(xn, zn, xp, zp)
        gl.Color(r,g,0,0.50)
        gl.PolygonMode(GL.FRONT_AND_BACK, GL.LINE)
        gl.Rect(xn, zn, xp, zp)
        gl.PolygonMode(GL.FRONT_AND_BACK, GL.FILL)
      else
        local bit = own and 0x10 or 0x01
        gl.StencilMask(bit)
        gl.StencilFunc(mode == "stencil" and GL.ALWAYS or GL.NOTEQUAL, 0, bit)
        gl.Color(r,g,0,0.22)
        DrawMyBox(xn-1,minY-200,zn-1, xp+1,maxY+500,zp+1)
      end
    end
  end
end

function widget:Initialize()
  self:ViewResize(widgetHandler:GetViewSizes())
  -- The ready panel belongs to LuaRules. Leave its clicks out of the build queue.
  widgetHandler:RegisterGlobal("SetStartPanelBounds", function(l,b,r,t)
    WG.IsAboveStartPanel = l and function(x,y)
      return x >= l and x < r and y >= b and y < t
    end
  end)
  for _,id in ipairs(Spring.GetTeamList()) do
    if id ~= Spring.GetGaiaTeamID() then
      teams[#teams+1] = teamInfo(id)
    end
  end
  self:RebuildZones()

  -- cone list for world start positions
  coneList = gl.CreateList(function()
    local h = 100
    local r = 25
    local divs = 32
    gl.BeginEnd(GL.TRIANGLE_FAN, function()
      gl.Vertex( 0, h,  0)
      for i = 0, divs do
        local a = i * ((math.pi * 2) / divs)
        local cosval = math.cos(a)
        local sinval = math.sin(a)
        gl.Vertex(r * sinval, 0, r * cosval)
      end
    end)
  end)
end

function widget:RebuildZones()
  rotation = fog and Spring.GetMiniMapRotation()
  if xformList then
    gl.DeleteList(xformList)
    gl.DeleteList(startboxDListStencil)
    gl.DeleteList(startboxDListColor)
  end
  xformList = gl.CreateList(function()
    gl.LoadIdentity()
    if fog then
      gl.Translate(0.5, 0.5, 0)
      gl.Rotate(math.deg(rotation), 0, 0, 1)
      gl.Translate(-0.5, -0.5, 0)
    end
    gl.Translate(0, 1, 0)
    gl.Scale(1 / msx, -1 / msz, 1)
    gl.LineWidth(1.49)
    drawZones("minimap")
    gl.LineWidth(1)
  end)
  startboxDListStencil = gl.CreateList(drawZones, "stencil")
  startboxDListColor = gl.CreateList(drawZones, "color")
end

function widget:PlayerChanged(playerID)
  if fog and playerID == Spring.GetMyPlayerID() then self:RebuildZones() end
end

function widget:Shutdown()
  WG.IsAboveStartPanel = nil
  gl.DeleteList(xformList)
  gl.DeleteList(coneList)
  gl.DeleteList(startboxDListStencil)
  gl.DeleteList(startboxDListColor)
end

local function DrawStartboxes3dWithStencil()
  gl.DepthMask(false);
  if (gl.DepthClamp) then gl.DepthClamp(true); end

  gl.DepthTest(true);
  gl.StencilTest(true);
  gl.ColorMask(false, false, false, false);
  gl.Culling(false);

  gl.StencilOp(GL.KEEP, GL.INVERT, GL.KEEP);

  gl.CallList(startboxDListStencil);   --// draw

  gl.Culling(GL.BACK);
  gl.DepthTest(false);

  gl.ColorMask(true, true, true, true);

  gl.CallList(startboxDListColor);   --// draw

  if (gl.DepthClamp) then gl.DepthClamp(false); end
  gl.StencilTest(false);
  gl.DepthTest(true);
  gl.Culling(false);
end

function widget:DrawWorld()
  -- DrawWorld also runs with the minimap disabled.
  if Spring.GetGameFrame() > 0 then
    widgetHandler:RemoveWidget()
    return
  end

  gl.Fog(false)
  DrawStartboxes3dWithStencil()
  local elapsed = Spring.DiffTimers(Spring.GetTimer(), startTimer)
  local alpha = 0.5 + math.abs(((elapsed * 3) % 1) - 0.5)
  local teamOnly = restricted()
  for _, t in ipairs(teams) do
    local x, y, z = Spring.GetTeamStartPosition(t.id)
    t.visible = x and x > 0 and z > 0 and y > -500 and Spring.GetTeamRulesParam(t.id, "isNewbie") ~= 1
      and (not teamOnly or t.ally == Spring.GetMyAllyTeamID())
    if t.visible then
      t.x, t.y, t.z = x, y, z
      gl.PushMatrix()
      gl.Translate(x, y, z)
      gl.Color(t.color[1],t.color[2],t.color[3],alpha)
      gl.CallList(coneList)
      gl.PopMatrix()
    end
  end
  gl.Color(1,1,1,1)
  gl.Fog(true)
end

function widget:DrawScreenEffects()
  if Spring.IsGUIHidden() then return end
  -- Batch moving labels instead of recompiling a list for each camera move.
  ui.BeginText()
  for _, t in ipairs(teams) do
    if t.visible then
      local sx, sy, depth = Spring.WorldToScreenCoords(t.x,t.y+120,t.z)
      if depth < 1 then
        local c = t.color
        ui.Print(t.name,sx,sy,fontSize,"cn",0.30+0.70*c[1],0.30+0.70*c[2],0.30+0.70*c[3],1)
      end
    end
  end
  ui.EndText()
end

function widget:DrawInMiniMap()
  if fog and rotation ~= Spring.GetMiniMapRotation() then self:RebuildZones() end
  local elapsed = Spring.DiffTimers(Spring.GetTimer(),startTimer)
  if elapsed < 0.7 then return end
  local pulse = 2 * math.abs(((elapsed * 3) % 1) - 0.5)
  gl.PushMatrix()
  gl.CallList(xformList)
  for _, t in ipairs(teams) do
    if t.visible then
      gl.PointSize(11)
      gl.Color(pulse,pulse,pulse)
      gl.BeginEnd(GL.POINTS, gl.Vertex, t.x, t.z)
      gl.PointSize(7.5)
      gl.Color(t.color)
      gl.BeginEnd(GL.POINTS, gl.Vertex, t.x, t.z)
    end
  end
  gl.PointSize(1)
  gl.Color(1,1,1,1)
  gl.PopMatrix()
end
