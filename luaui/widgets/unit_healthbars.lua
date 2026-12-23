--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  author:  jK
--
--  Copyright (C) 2007,2008,2009.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "HealthBars",
    desc      = "Gives various informations about units in form of bars.",
    author    = "jK",
    date      = "2009",
    license   = "GNU GPL, v2 or later",
    layer     = -10,
    enabled   = true  --  loaded by default?
  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local barHeight = 3
local barWidth  = 14  --// (barWidth)x2 total width!!!
local barAlpha  = 0.9

local featureBarHeight = 3
local featureBarWidth  = 10
local featureBarAlpha  = 0.6

local drawBarTitles = true
local titlesAlpha   = 0.3*barAlpha

local drawFullHealthBars = false

local drawFeatureHealth  = true
local featureTitlesAlpha = featureBarAlpha * titlesAlpha/barAlpha
local featureHpThreshold = 0.85

local infoDistance = 450000 --max squared distance at which text it drawn for healthbars
local maxFeatureInfoDistance = 45000 --max squared distance at which text it drawn for features
local maxFeatureDistance = 1500000 --max squared distance at which any info is drawn for features
local maxUnitDistance = 5000000 --max squared distance at which any info is drawn for units  MUST BE LARGER THAN FOR FEATURES!

local HighPing = false
local FPSCount = Spring.GetFPS()
local FPSLimit = 6

local drawJumpJet        = Spring.GetGameRulesParam("jumpJets")

local minReloadTime = 4 --// in seconds

local drawStunnedOverlay = true

--// this table is used to shows the hp of perimeter defence, and filter it for default wreckages
local walls = {dragonsteeth=true,dragonsteeth_core=true,fortification=true,fortification_core=true,floatingteeth=true,floatingteeth_core=true}

local stockpileH = 24
local stockpileW = 12

local destructableFeature = {}
local drawnFeature = {}

-------------------------------------------------------------------------------
--------------------------------------------------------------------------------

--// colors
local bkBottom   = { 0.40,0.40,0.40,barAlpha }
local bkTop      = { 0.10,0.10,0.10,barAlpha }
local hpcolormap = { {0.8, 0.0, 0.0, barAlpha},  {0.8, 0.6, 0.0, barAlpha}, {0.0,0.70,0.0,barAlpha} }
local bfcolormap, healthLabels = {}, {}

local fbkBottom   = { 0.40,0.40,0.40,featureBarAlpha }
local fbkTop      = { 0.06,0.06,0.06,featureBarAlpha }
local fhpcolormap = { {0.8, 0.0, 0.0, featureBarAlpha},  {0.8, 0.6, 0.0, featureBarAlpha}, {0.0,0.70,0.0,featureBarAlpha} }

local barColors = {
  emp     = { 0.50,0.50,1.00,barAlpha },
  emp_p   = { 0.40,0.40,0.80,barAlpha },
  emp_b   = { 0.60,0.60,0.90,barAlpha },
  capture = { 1.00,0.50,0.00,barAlpha },
  build   = { 0.75,0.75,0.75,barAlpha },
  stock   = { 0.50,0.50,0.50,barAlpha },
  reload  = { 0.00,0.60,0.60,barAlpha },
  shield  = { 0.20,0.60,0.60,barAlpha },
  jump    = { 0.00,0.90,0.00,barAlpha },
  stalled = { 0.10,0.10,0.30,barAlpha },
  resurrect = { 1.00,0.50,0.00,featureBarAlpha },
  reclaim   = { 0.75,0.75,0.75,featureBarAlpha },
}

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local blink = false
local gameFrame = 0

local empDecline = 1/40

local cx, cy, cz = 0,0,0 --// camera pos
local paraUnits   = {}

-- Recoil updates the model buffer with interpolated positions every draw.
-- Only submit visible units with a single health bar. Health and colors
-- still come from the normal visibility-checked Lua queries.
local batchShader, barVBO, barVAO

-- Cache all integer percentages with the engine font once. The red
-- channel stores coverage, including the separate title and text opacities.
local labelAtlas -- nil before first draw, false if the normal text path is needed
local function initLabels()
  labelAtlas = false
  local font = gl.LoadFont(Spring.GetConfigString("FontFile", "fonts/FreeSansBold.otf"),
    Spring.GetConfigInt("FontSize", 23), Spring.GetConfigInt("FontOutlineWidth", 2),
    Spring.GetConfigFloat("FontOutlineWeight", 25))
  if not font then return end
  -- The geometry shader addresses 8 by 13 cells, each covering a
  -- 40 by 8 area in billboard coordinates. Leave padding around each
  -- label for filtering and align its baseline to the original text.
  local scale = 8
  local w, h = 8*40*scale, 13*8*scale
  local texture = gl.CreateTexture(w, h, {
    fbo = true, format = 0x8229, -- GL_R8
    min_filter = GL.LINEAR, mag_filter = GL.LINEAR,
  })
  if texture then
    gl.RenderToTexture(texture, function()
      gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 0)
      gl.Translate(-1, -1, 0)
      gl.Scale(2*scale/w, 2*scale/h, 1)
      local percentageY = math.ceil(4 * font.descender)
      local titleX = -math.floor(1.25 * font:GetTextWidth("health"))
      font:Begin()
      for hp = 0, 100 do
        local x, y = hp%8 * 40 + 32, math.floor(hp/8) * 8 + 3.25
        local offset = math.floor(barWidth + 1 + 4 * font:GetTextWidth(healthLabels[hp]))
        font:SetTextColor(1, 1, 1, barAlpha)
        font:Print(healthLabels[hp], x-offset, y+percentageY, 4, "dn")
        if drawBarTitles then
          font:SetTextColor(1, 1, 1, titlesAlpha)
          font:Print("health", x+titleX, y, 2.5, "dn")
        end
      end
      font:End()
      labelAtlas = texture
    end)
    if not labelAtlas then gl.DeleteTexture(texture) end
  end
  gl.DeleteFont(font)
  if labelAtlas then
    gl.UseShader(batchShader)
    gl.Uniform(gl.GetUniformLocation(batchShader, "labelDistanceSq"), infoDistance)
    gl.UseShader(0)
  end
end

local batchCapacity = 0
local function releaseBatch()
  if barVAO then barVAO:Delete() end
  if barVBO then barVBO:Delete() end
  barVAO, barVBO, batchCapacity = nil, nil, 0
end

local function ensureBatch(count)
  if count <= batchCapacity then return end
  local size = math.max(128, count, 2 * batchCapacity)
  releaseBatch()
  barVBO = gl.GetVBO(GL.ARRAY_BUFFER, true)
  barVBO:Define(size, {
    {id=0, name="instanceData", type=GL.UNSIGNED_INT, size=4},
    {id=1, name="bar", size=2},
    {id=2, name="colorAndPercent", size=4},
  })
  barVAO = gl.GetVAO()
  barVAO:AttachVertexBuffer(barVBO)
  batchCapacity = size
end

local function createBatchShader()
  local modelDef = gl.GetEngineModelUniformDataDef()
  if not modelDef then return end
  -- Use the engine's member layout for the array at SSBO binding 1.
  return gl.CreateShader({
    vertex = [[
      #version 430 compatibility
      struct Model { ]] .. modelDef:match("{(.-)}") .. [[ };
      layout(std140, binding=1) readonly buffer Models { Model models[]; };
      layout(location=0) in uvec4 instanceData;
      layout(location=1) in vec2 bar;
      layout(location=2) in vec4 colorAndPercent;
      uniform float maxDistanceSq, labelDistanceSq;
      uniform vec4 backgroundTop;
      flat out int label;
      out vec4 fill;
      out float progress;
      void main() {
        vec3 pos = models[instanceData.y].drawPos.xyz;
        vec3 delta = pos - gl_ModelViewMatrixInverse[3].xyz;
        float dist = dot(delta, delta);
        progress = dist <= maxDistanceSq ? bar.y : -1.0;
        label = dist <= labelDistanceSq ? int(colorAndPercent.w) : -1;
        fill = vec4(colorAndPercent.rgb, backgroundTop.a);
        pos.y += bar.x;
        gl_Position = gl_ModelViewMatrix * vec4(pos, 1.0);
      }
    ]],
    geometry = [[
      #version 430 compatibility
      layout(points) in;
      layout(triangle_strip, max_vertices = 12) out;
      in vec4 fill[];
      flat in int label[];
      out vec2 labelUV;
      in float progress[];
      uniform vec2 size;
      uniform vec4 backgroundTop, backgroundBottom;
      out vec4 tint;

      void corner(float x, float y, vec4 color, vec2 uv) {
        labelUV = uv;
        tint = color;
        gl_Position = gl_ProjectionMatrix * (gl_in[0].gl_Position + vec4(x, y, 0.0, 0.0));
        EmitVertex();
      }
      void strip(float left, float right, vec4 bottom, vec4 top) {
        corner(left, 0.0, bottom, vec2(-1.0));
        corner(right, 0.0, bottom, vec2(-1.0));
        corner(left, size.y, top, vec2(-1.0));
        corner(right, size.y, top, vec2(-1.0));
        EndPrimitive();
      }
      void main() {
        if (progress[0] < 0.0) return;
        float split = mix(-size.x, size.x, progress[0]);
        strip(-size.x, split, fill[0], vec4(fill[0].rgb * 1.5, fill[0].a));
        strip(split, size.x, backgroundBottom, backgroundTop);
        if (label[0] >= 0) {
          vec2 cell = vec2(label[0] % 8, label[0] / 8);
          vec2 grid = vec2(8.0,13.0);
          corner(-32.0, -3.0, vec4(1.0), cell / grid);
          corner(  8.0, -3.0, vec4(1.0), (cell+vec2(1,0)) / grid);
          corner(-32.0,  5.0, vec4(1.0), (cell+vec2(0,1)) / grid);
          corner(  8.0,  5.0, vec4(1.0), (cell+vec2(1,1)) / grid);
          EndPrimitive();
        }
      }
    ]],
    fragment = [[
      #version 430 compatibility
      in vec4 tint;
      in vec2 labelUV;
      uniform sampler2D labels;
      void main() {
        gl_FragColor = tint;
        if (labelUV.x >= 0.0) {
          gl_FragColor.a = texture(labels, labelUV).r;
          if (gl_FragColor.a == 0.0) discard;
        }
      }
    ]],
    uniformInt = {labels = 0},
    uniformFloat = {labelDistanceSq = -1, maxDistanceSq = maxUnitDistance, size = {barWidth, barHeight}, backgroundTop = bkTop, backgroundBottom = bkBottom},
  })
end

local barShader
local barDList
local barFeatureDList
local UnitMorphs  = {}
local UnitUpgrades = {}
local MAXunits = tonumber(Spring.GetModOptions().maxunits) or 500


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

--// speedup (there are a lot more localizations, but they are in limited scope cos we are running out of upvalues)
local glColor         = gl.Color
local glMyText        = gl.FogCoord
local floor           = math.floor

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

-- F9 and the Options switch control the same call-ins. Leave the widget
-- loaded so that disabling custom bars does not turn native bars back on.
local barsVisible = true
local function setVisible(value)
  barsVisible = value
  if value then
    widgetHandler:UpdateCallIn('DrawWorld')
    widgetHandler:UpdateCallIn('Update')
  else
    widgetHandler:RemoveCallIn('DrawWorld')
    widgetHandler:RemoveCallIn('Update')
  end
end

local function showhealthbars(cmd, line, words)
  if words[1] then
    setVisible(words[1] ~= "0")
  else
    setVisible(not barsVisible)
  end
end

function widget:GetConfigData()
  return {visible = barsVisible}
end

function widget:SetConfigData(data)
  barsVisible = data.visible ~= false
  if WG.healthbars then setVisible(barsVisible) end
end

function widget:Initialize()
  WG.healthbars = {getVisible = function() return barsVisible end, setVisible = setVisible}
  if not barsVisible then setVisible(false) end
  widgetHandler:RegisterGlobal('DrawManager_healthbars', DrawStatus)
  widgetHandler:RegisterGlobal('MorphUpdate', MorphUpdate)
  widgetHandler:RegisterGlobal('MorphFinished', MorphFinished)
  widgetHandler:RegisterGlobal('MorphStart', MorphStart)
  widgetHandler:RegisterGlobal('MorphStop', MorphStop)
  widgetHandler:RegisterGlobal('UpgradeStart', UpgradeStart)
  widgetHandler:RegisterGlobal('UpgradeStop', UpgradeStop)

  widgetHandler:RegisterGlobal('MorphDrawProgress', function() return true end)

  --// catch f9
  Spring.SendCommands({"showhealthbars 0"})
  Spring.SendCommands({"showrezbars 0"})
  widgetHandler:AddAction("showhealthbars", showhealthbars)
  Spring.SendCommands({"unbind f9 showhealthbars"})
  Spring.SendCommands({"bind f9 luaui showhealthbars"})

  --// find real primary weapon and its reloadtime
  for _,ud in pairs(UnitDefs) do
    ud.reloadTime    = 0;
    ud.primaryWeapon = 0;
    ud.shieldPower   = 0;

    for i=1,#ud.weapons do
      local WeaponDefID = ud.weapons[i].weaponDef;
      local WeaponDef   = WeaponDefs[ WeaponDefID ];
      if (WeaponDef.reload>ud.reloadTime) then
        ud.reloadTime    = WeaponDef.reload;
        ud.primaryWeapon = i;
      end
    end
    local shieldDefID = ud.shieldWeaponDef
    ud.shieldPower = ((shieldDefID)and(WeaponDefs[shieldDefID].shieldPower))or(-1)
  end

  for i = 1, #FeatureDefs do
    destructableFeature[i] = FeatureDefs[i].destructable
    drawnFeature[i] = (FeatureDefs[i].drawTypeString=="model") 
  end

  --// wow, using a buffered list can give 1-2 frames in extreme(!) situations :p
  for hp=0,100 do
    bfcolormap[hp] = {GetColor(hpcolormap,hp*0.01)}
    healthLabels[hp] = hp .. "%"
  end

  --// create bar shader
  if (gl.CreateShader) then
    batchShader = createBatchShader()
    if not batchShader then Spring.Echo('[HealthBars] Batch shader failed', gl.GetShaderLog()) end
    barShader = gl.CreateShader({
      vertex = [[
        #define barColor gl_MultiTexCoord1
        #define progress gl_MultiTexCoord2.x
        #define offset   gl_MultiTexCoord2.y

        void main()
        {
           // switch between font rendering and bar rendering
           if (gl_FogCoord>0.5f) {
             gl_TexCoord[0]= gl_TextureMatrix[0]*gl_MultiTexCoord0;
             gl_FrontColor = gl_Color;
             gl_Position   = ftransform();
             return;
           }

           if (gl_Vertex.w>0) {
             gl_FrontColor = gl_Color;
             if (gl_Vertex.z>0.0) {
               gl_Vertex.x -= (1.0-progress)*gl_Vertex.z;
               gl_Vertex.z  = 0.0;
             }
           }else{
             if (gl_Vertex.y>0.0) {
               gl_FrontColor = vec4(barColor.rgb*1.5,barColor.a);
             }else{
               gl_FrontColor = barColor;
             }
             if (gl_Vertex.z>1.0) {
               gl_Vertex.x += progress*gl_Vertex.z;
               gl_Vertex.z  = 0.0;
             }
             gl_Vertex.w  = 1.0;
           }

           gl_Vertex.y += offset;
           gl_Position  = gl_ModelViewProjectionMatrix*gl_Vertex;
         }
      ]],
    });

    if (barShader) then
      barDList = gl.CreateList(function()
        gl.BeginEnd(GL.QUADS,function()
          gl.Vertex(-barWidth,0,        0,0);
          gl.Vertex(-barWidth,0,        barWidth*2,0);
          gl.Vertex(-barWidth,barHeight,barWidth*2,0);
          gl.Vertex(-barWidth,barHeight,0,0);

          gl.Color(bkBottom);
          gl.Vertex(barWidth,0,        0,         1);
          gl.Vertex(barWidth,0,        barWidth*2,1);
          gl.Color(bkTop);
          gl.Vertex(barWidth,barHeight,barWidth*2,1);
          gl.Vertex(barWidth,barHeight,0,         1);
        end)
      end)

      barFeatureDList = gl.CreateList(function()
        gl.BeginEnd(GL.QUADS,function()
          gl.Vertex(-featureBarWidth,0,               0,0);
          gl.Vertex(-featureBarWidth,0,               featureBarWidth*2,0);
          gl.Vertex(-featureBarWidth,featureBarHeight,featureBarWidth*2,0);
          gl.Vertex(-featureBarWidth,featureBarHeight,0,0);

          gl.Color(fbkBottom);
          gl.Vertex(featureBarWidth,0,               0,         1);
          gl.Vertex(featureBarWidth,0,               featureBarWidth*2,1);
          gl.Color(fbkTop);
          gl.Vertex(featureBarWidth,featureBarHeight,featureBarWidth*2,1);
          gl.Vertex(featureBarWidth,featureBarHeight,0,         1);
        end)
      end)
    end
  end

end

function widget:Shutdown()
  WG.healthbars = nil
  widgetHandler:DeregisterGlobal('DrawManager_healthbars', DrawStatus)
  widgetHandler:DeregisterGlobal('MorphUpdate', MorphUpdate)
  widgetHandler:DeregisterGlobal('MorphFinished', MorphFinished)
  widgetHandler:DeregisterGlobal('MorphStart', MorphStart)
  widgetHandler:DeregisterGlobal('MorphStop', MorphStop)
  widgetHandler:DeregisterGlobal('MorphDrawProgress')

  --// catch f9
  widgetHandler:RemoveAction("showhealthbars", showhealthbars)
  Spring.SendCommands({"unbind f9 luaui"})
  Spring.SendCommands({"bind f9 showhealthbars"})
  Spring.SendCommands({"showhealthbars 1"})
  Spring.SendCommands({"showrezbars 1"})

  if (barShader) then
    gl.DeleteShader(barShader)
  end
  releaseBatch()
  if labelAtlas then gl.DeleteTexture(labelAtlas) end
  if batchShader then gl.DeleteShader(batchShader) end
  if (barDList) then
    gl.DeleteList(barDList)
    gl.DeleteList(barFeatureDList)
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
function DrawStatus(_,fps,ping)
    FPSCount = fps
    HighPing = ping
end


function GetColor(colormap,slider)
  local coln = #colormap
  if (slider>=1) then
    local col = colormap[coln]
    return col[1],col[2],col[3],col[4]
  end
  if (slider<0) then slider=0 elseif(slider>1) then slider=1 end
  local posn  = 1+(coln-1) * slider
  local iposn = floor(posn)
  local aa    = posn - iposn
  local ia    = 1-aa

  local col1,col2 = colormap[iposn],colormap[iposn+1]

  return col1[1]*ia + col2[1]*aa, col1[2]*ia + col2[2]*aa,
         col1[3]*ia + col2[3]*aa, col1[4]*ia + col2[4]*aa
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local DrawUnitBar
local DrawFeatureBar
local DrawStockpile

do
  --//speedup
  local GL_QUADS        = GL.QUADS
  local glVertex        = gl.Vertex
  local glBeginEnd      = gl.BeginEnd
  local glMultiTexCoord = gl.MultiTexCoord
  local glTexRect       = gl.TexRect
  local glTexture       = gl.Texture
  local glCallList      = gl.CallList
  local glText          = gl.Text

  local function DrawGradient(left,top,right,bottom,topclr,bottomclr)
    glColor(bottomclr)
    glVertex(left,bottom)
    glVertex(right,bottom)
    glColor(topclr)
    glVertex(right,top)
    glVertex(left,top)
  end

  local brightClr = {}
  function DrawUnitBar(offsetY,percent,color)
    if (barShader) then
      glMultiTexCoord(1,color)
      glMultiTexCoord(2,percent,offsetY)
      glCallList(barDList)
      return;
    end

    brightClr[1] = color[1]*1.5; brightClr[2] = color[2]*1.5; brightClr[3] = color[3]*1.5; brightClr[4] = color[4]
    local progress_pos= -barWidth+barWidth*2*percent-1
    local bar_Height  = barHeight+offsetY
    if percent<1 then glBeginEnd(GL_QUADS,DrawGradient,progress_pos, bar_Height, barWidth, offsetY, bkTop,bkBottom) end
    glBeginEnd(GL_QUADS,DrawGradient,-barWidth, bar_Height, progress_pos, offsetY,brightClr,color)
  end

  function DrawFeatureBar(offsetY,percent,color)
    if (barShader) then
      glMultiTexCoord(1,color)
      glMultiTexCoord(2,percent,offsetY)
      glCallList(barFeatureDList)
      return;
    end

    brightClr[1] = color[1]*1.5; brightClr[2] = color[2]*1.5; brightClr[3] = color[3]*1.5; brightClr[4] = color[4]
    local progress_pos = -featureBarWidth+featureBarWidth*2*percent
    glBeginEnd(GL_QUADS,DrawGradient,progress_pos, featureBarHeight+offsetY, featureBarWidth, offsetY, fbkTop,fbkBottom)
    glBeginEnd(GL_QUADS,DrawGradient,-featureBarWidth, featureBarHeight+offsetY, progress_pos, offsetY, brightClr,color)
  end

  function DrawStockpile(numStockpiled,numStockpileQued)
    --// DRAW STOCKPILED MISSLES
    glColor(1,1,1,1)
    glTexture("LuaUI/Images/nuke.png")
    local xoffset = barWidth+16
    for i=1,((numStockpiled>3) and 3) or numStockpiled do
      glTexRect(xoffset,-(11*barHeight-2)-stockpileH,xoffset-stockpileW,-(11*barHeight-2))
      xoffset = xoffset-8
    end
    glTexture(false)

    glText(numStockpiled..'/'..numStockpileQued,barWidth+1.7,-(11*barHeight-2)-16,6.5,"cno")
  end

end --//end do


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local AddBar
local DrawBars
local barsN = 0
local bars = {}

do
  --//speedup
  local glColor      = gl.Color
  local glText       = gl.Text

  local maxBars = 20
  local barHeightL = barHeight + 2
  local barStart   = -(barWidth + 1)
  local fBarHeightL = featureBarHeight + 2
  local fBarStart   = -(featureBarWidth + 1)

  for i=1,maxBars do bars[i] = {} end

  function AddBar(title,progress,color_index,text,color)
    barsN = barsN + 1
    local barInfo    = bars[barsN]
    barInfo.title    = title
    barInfo.progress = progress
    barInfo.color    = color or barColors[color_index]
    barInfo.text     = text
  end

  -- Batch all labels sharing this billboard's transform.
  local function drawLabels(startX, step, alpha, titleAlpha)
    if barShader then glMyText(1) end
    gl.BeginText()
    local y = 0
    for i = 1, barsN do
      local bar = bars[i]
      glColor(1, 1, 1, alpha)
      glText(bar.text, startX, y, 4, "r")
      if drawBarTitles then
        glColor(1, 1, 1, titleAlpha)
        glText(bar.title, 0, y, 2.5, "cd")
      end
      y = y - step
    end
    gl.EndText()
    if barShader then glMyText(0) end
  end

  function DrawBars(fullText)
    for i = 1, barsN do
      DrawUnitBar(-(i-1)*barHeightL, bars[i].progress, bars[i].color)
    end
    if fullText and barsN > 0 then drawLabels(barStart, barHeightL, barAlpha, titlesAlpha) end
    barsN = 0
  end

  function DrawBarsFeature(fullText)
    for i = 1, barsN do
      DrawFeatureBar(-(i-1)*fBarHeightL, bars[i].progress, bars[i].color)
    end
    if fullText then drawLabels(fBarStart, fBarHeightL, featureBarAlpha, featureTitlesAlpha) end
    barsN = 0
  end

end --//end do


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local DrawUnitInfos
-- Simulation data is stable between ticks. Skip only units that have
-- actually been checked and had nothing to draw, never distance-only skips.
local visibleFeatures, visibleUnits = {}, {}
local emptyFrame, unitInfo = {}, {}
local candidates, candidateCount, candidateFrame = {}, 0, nil
local idsDirty = false
-- Keep units near the label boundary on the live path during interpolation.
local cameraMargin = 32
local labelDistance = (math.sqrt(infoDistance) + 2 * cameraMargin)^2

-- Unit IDs can be reused. Refresh the engine's buffer references even if
-- the next visible list happens to contain the same IDs in the same order.
local function invalidateUnit(self, unitID)
  if unitInfo[unitID] then
    unitInfo[unitID], emptyFrame[unitID] = nil, nil
    candidateFrame, idsDirty = nil, true
  end
end

widget.UnitCreated = invalidateUnit
widget.UnitDestroyed = invalidateUnit
widget.UnitLeftLos = invalidateUnit

function widget:PlayerChanged()
  unitInfo, emptyFrame = {}, {}
  candidateFrame, idsDirty = nil, true
  for i = 1, #visibleFeatures do visibleFeatures[i].emptyFrame = nil end
end

do
  --//speedup
  local glTranslate     = gl.Translate
  local glPushMatrix    = gl.PushMatrix
  local glPopMatrix     = gl.PopMatrix
  local glBillboard     = gl.Billboard
  local GetUnitIsStunned     = Spring.GetUnitIsStunned
  local GetUnitHealth        = Spring.GetUnitHealth
  local GetUnitWeaponState   = Spring.GetUnitWeaponState
  local GetUnitShieldState   = Spring.GetUnitShieldState
  local GetUnitViewPosition  = Spring.GetUnitViewPosition
  local GetUnitStockpile     = Spring.GetUnitStockpile
  local GetUnitRulesParam    = Spring.GetUnitRulesParam

  local customInfo = {}

  local GetUnitDefID = Spring.GetUnitDefID

  local function getUnitInfo(unitID)
    local unitDefID = GetUnitDefID(unitID)
    if not unitDefID then return end
    local ci = customInfo[unitDefID]
    if not ci then
      local ud = UnitDefs[unitDefID]
      ci = {
        height        = ud.height + 14,
        canJump       = ud.customParams.canjump == "1" or GetUnitRulesParam(unitID, "jumpReload"),
        maxShield     = ud.shieldPower,
        canStockpile  = ud.canStockpile,
        reloadTime    = ud.reloadTime,
        primaryWeapon = ud.primaryWeapon,
      }
      ci.simple = not drawFullHealthBars and ci.maxShield <= 0 and not ci.canStockpile
        and ci.reloadTime < minReloadTime and not (drawJumpJet and ci.canJump)
      customInfo[unitDefID] = ci
    end
    unitInfo[unitID] = ci
    return ci
  end

  function DrawUnitInfos(unitID)
    local ci = unitInfo[unitID] or getUnitInfo(unitID)
    if not ci then return end
    local hp100
    local reload, reloaded, reloadFrame
    local numStockpiled, numStockpileQued
    local health,maxHealth,paralyzeDamage,capture,build = GetUnitHealth(unitID)
    -- Most units need neither an interpolated position nor a distance test.
    local simple = ci.simple and health and maxHealth and build == 1
        and (paralyzeDamage or 0) == 0 and (capture or 0) == 0 and not UnitMorphs[unitID]
    if simple and health >= maxHealth then
      emptyFrame[unitID] = gameFrame
      return
    end

    -- The GPU tests both bar and label distance using interpolated positions.
    if batchShader and labelAtlas and simple and health > 0 then
      return ci.height, health / maxHealth
    end

    local ux, uy, uz = GetUnitViewPosition(unitID)
    if ux == nil then
        return
    end

    local dx, dy, dz = ux-cx, uy-cy, uz-cz
    local dist = dx*dx + dy*dy + dz*dz
    if dist > maxUnitDistance then return end
    local fullText = dist <= infoDistance

    if (not maxHealth)or(maxHealth<1) then maxHealth=1 end
    if (not build)     then build=1   end

    local emp = (paralyzeDamage or 0)/maxHealth
    local hp  = (health or 0)/maxHealth

    --// BARS //-----------------------------------------------------------------------------
      --// Shield
      if (ci.maxShield>0) then
        local shieldOn,shieldPower = GetUnitShieldState(unitID)
        if (shieldOn)and(build==1)and(shieldPower<ci.maxShield) then
          shieldPower = shieldPower / ci.maxShield
          AddBar("shield",shieldPower,"shield",(fullText and floor(shieldPower*100)..'%') or '')
        end
      end

      --// HEALTH
      if (health) and ((drawFullHealthBars)or(hp<1)) and ((build==1)or(build-hp>=0.01)) then
        hp100 = floor(hp*100)
        if (hp100<0) then hp100=0 elseif (hp100>100) then hp100=100 end
        if (drawFullHealthBars)or(hp100<100) and not (hp<0) then
          AddBar("health", hp, nil, healthLabels[hp100], bfcolormap[hp100])
        end
      end

      --// BUILD
      if (build<1) then
        AddBar("building",build,"build",(fullText and floor(build*100)..'%') or '')
      end

      --// STOCKPILE
      if (ci.canStockpile) then
        local stockpileBuild
        numStockpiled,numStockpileQued,stockpileBuild = GetUnitStockpile(unitID)
        if (numStockpiled) then
          stockpileBuild = stockpileBuild or 0
          if (stockpileBuild>0) then
            AddBar("stockpile",stockpileBuild,"stock",(fullText and floor(stockpileBuild*100)..'%') or '')
          end
        end
      else
        numStockpiled = false
      end


        --// MORPHING
      local morph = UnitMorphs[unitID]
      if morph then
        local infotext = ''
        infotext = floor(morph.progress*100)..'%'
        if (morph.progress >= 1.0) and Spring.GetTeamUnitCount(Spring.GetUnitTeam(unitID)) > MAXunits then
          AddBar("Stalled",0.99,"stalled",infotext or '')
        else
          AddBar("morph",morph.progress,"build",infotext or '')
        end
      end

      local upgrade = WG["unitInUpgrade"][unitID]
      --// PARALYZE
      if (emp>0.01)and(hp>0.01)and(emp<1e8)and(not morph) and not upgrade then 
        local stunned = GetUnitIsStunned(unitID) 
        local infotext = ""
        if (stunned) then
          paraUnits[#paraUnits+1]=unitID
          if (fullText) then
            infotext = floor((paralyzeDamage-maxHealth)/(maxHealth*empDecline)) .. 's'
          end
          emp = 1
        else
          if (emp>1) then emp=1 end
          if (fullText) then
            infotext = floor(emp*100)..'%'
          end
        end
        local empcolor_index = (stunned and ((blink and "emp_b") or "emp_p")) or ("emp")
	  if not (Spring.GetUnitRulesParam(unitID,"Morphing") == 1) then
          AddBar("paralyze",emp,empcolor_index,infotext)
	  end
      end

      --// CAPTURE
      if ((capture or -1)>0) then
        AddBar("capture",capture,"capture",(fullText and floor(capture*100)..'%') or '')
      end

      --// RELOAD
      if (ci.reloadTime>=minReloadTime) then
        _,reloaded,reloadFrame = GetUnitWeaponState(unitID,ci.primaryWeapon)
        if (reloaded==false) then
          reload = 1 - ((reloadFrame-gameFrame)/30) / ci.reloadTime;
          reload = math.max(reload,0)
          AddBar("reload",reload,"reload",(fullText and floor(reload*100)..'%') or '')
        end
      end
      
        --// JUMPJET
      if (drawJumpJet)and(ci.canJump) then
        local jumpReload = GetUnitRulesParam(unitID,"jumpReload")
        if (jumpReload and (jumpReload>0) and (jumpReload<1)) then
          AddBar("jump",jumpReload,"jump",(fullText and floor(jumpReload*100)..'%') or '')
        end
      end

    if batchShader and (labelAtlas or dist > labelDistance) and not numStockpiled and barsN == 1 and bars[1].title == "health" then
      barsN = 0
      return ci.height, bars[1].progress
    end
    if (barsN>0)or(numStockpiled) then
      glPushMatrix()
      glTranslate(ux, uy+ci.height, uz )
      glBillboard()

      --// STOCKPILE ICON
      if (numStockpiled) then
        if (barShader) then
          glMyText(1)
          DrawStockpile(numStockpiled,numStockpileQued)
          glMyText(0)
        else
          DrawStockpile(numStockpiled,numStockpileQued)
        end
      end

      --// DRAW BARS
      DrawBars(fullText)

      glPopMatrix()
    elseif health then
      emptyFrame[unitID] = gameFrame
    end
  end

end --// end do

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local DrawFeatureInfos

do
  --//speedup
  local glTranslate     = gl.Translate
  local glPushMatrix    = gl.PushMatrix
  local glPopMatrix     = gl.PopMatrix
  local glBillboard     = gl.Billboard
  local GetFeatureHealth     = Spring.GetFeatureHealth
  local GetFeatureResources  = Spring.GetFeatureResources

  local featureDefID
  local health,maxHealth,resurrect,reclaimLeft
  local hp

  local customInfo = {}
  local ci

  function DrawFeatureInfos(feature, fullText)
    local featureID, featureDefID = feature.id, feature.defID
    if (not customInfo[featureDefID]) then
      local featureDef   = FeatureDefs[featureDefID or -1] or {height=0,name=''}
      customInfo[featureDefID] = {
        height = featureDef.height+14,
        wall   = walls[featureDef.name],
      }
    end
    ci = customInfo[featureDefID]

    health,maxHealth,resurrect = GetFeatureHealth(featureID)
    if not health then return end
    _,_,_,_,reclaimLeft        = GetFeatureResources(featureID)
    if (not resurrect)   then resurrect=0 end
    if (not reclaimLeft) then reclaimLeft=1 end

    hp = (health or 0)/(maxHealth or 1)

    --// filter all walls and none resurrecting features
    if (resurrect == 0) and 
       (reclaimLeft == 1) and
       (hp >= featureHpThreshold)
    then
      feature.emptyFrame = gameFrame
      return
    end

    --// BARS //-----------------------------------------------------------------------------
      --// HEALTH
      if (hp<featureHpThreshold)and(drawFeatureHealth) then
        local hpcolor = {GetColor(fhpcolormap,hp)}
        AddBar("health",hp,nil,(fullText and floor(hp*100)..'%') or '',hpcolor)
      end

      --// RESURRECT
      if (resurrect>0) then
        AddBar("resurrect",resurrect,"resurrect",(fullText and floor(resurrect*100)..'%') or '')
      end

      --// RECLAIMING
      if (reclaimLeft>0 and reclaimLeft<1) then
        AddBar("reclaim",reclaimLeft,"reclaim",(fullText and floor(reclaimLeft*100)..'%') or '')
      end


    if (barsN>0) then
      glPushMatrix()
      glTranslate(feature.x, feature.y + ci.height, feature.z)
      glBillboard()

      --// DRAW BARS
      DrawBarsFeature(fullText)

      glPopMatrix()
    end
  end

end --// end do

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local DrawOverlays

do
  local GL_TEXTURE_GEN_MODE    = GL.TEXTURE_GEN_MODE
  local GL_EYE_PLANE           = GL.EYE_PLANE
  local GL_EYE_LINEAR          = GL.EYE_LINEAR
  local GL_T                   = GL.T
  local GL_S                   = GL.S
  local GL_ONE                 = GL.ONE
  local GL_SRC_ALPHA           = GL.SRC_ALPHA
  local GL_ONE_MINUS_SRC_ALPHA = GL.ONE_MINUS_SRC_ALPHA
  local glUnit                 = gl.Unit
  local glTexGen               = gl.TexGen
  local glTexCoord             = gl.TexCoord
  local glPolygonOffset        = gl.PolygonOffset
  local glBlending             = gl.Blending
  local glDepthTest            = gl.DepthTest
  local glTexture              = gl.Texture
  local GetCameraVectors       = Spring.GetCameraVectors
  local abs                    = math.abs

  function DrawOverlays()
    --// draw an overlay for stunned units
    if (drawStunnedOverlay)and(#paraUnits>0) then
      glDepthTest(true)
      glPolygonOffset(-2, -2)
      glBlending(GL_SRC_ALPHA, GL_ONE)
      
      
      glColor(0.25,0.25,1,0.25)
      for i=1,#paraUnits do
        glUnit(paraUnits[i],true)
      end
      local shift = widgetHandler:GetHourTimer() / 15
      
      glTexCoord(0,0)
      glTexGen(GL_T, GL_TEXTURE_GEN_MODE, GL_EYE_LINEAR)
      local cvs = GetCameraVectors()
      local v = cvs.right
      glTexGen(GL_T, GL_EYE_PLANE, v[1]*0.008,v[2]*0.008,v[3]*0.008, shift)
      glTexGen(GL_S, GL_TEXTURE_GEN_MODE, GL_EYE_LINEAR)
      v = cvs.forward
      glTexGen(GL_S, GL_EYE_PLANE, v[1]*0.008,v[2]*0.008,v[3]*0.008, shift)
      glTexture("LuaUI/Images/paralyzed.png")

      glColor(0.8,0.8,1,0.45)
      for i=1,#paraUnits do
        glUnit(paraUnits[i],true)
      end

      glTexture(false)
      glTexGen(GL_T, false)
      glTexGen(GL_S, false)
      glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
      glPolygonOffset(false)
      glDepthTest(false)

      paraUnits = {}
    end

  end

end --//end do


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------


do
  local GetCameraPosition    = Spring.GetCameraPosition
  local GetSmoothMeshHeight    = Spring.GetSmoothMeshHeight
  local IsGUIHidden         = Spring.IsGUIHidden
  local glDepthMask          = gl.DepthMask

  local ids, params, colors = {}, {}, {}
  local batchCount, uploadedCount = 0, 0
  local barsDirty = false
  local scanX, scanY, scanZ = 0, 0, 0

  local function checkUnit(id)
    if emptyFrame[id] == gameFrame then return end
    local height, progress = DrawUnitInfos(id)
    if height then
      local j, k = batchCount * 2, batchCount * 4
      batchCount = batchCount + 1
      if ids[batchCount] ~= id then
        ids[batchCount], idsDirty = id, true
      end
      -- Bar color is a fixed function of progress. Positions come directly
      -- from the engine's model buffer and do not require a Lua upload.
      if params[j+1] ~= height or params[j+2] ~= progress then
        local hp = math.min(100, math.max(0, floor(progress*100)))
        local color = bfcolormap[hp]
        params[j+1], params[j+2] = height, progress
        colors[k+1], colors[k+2], colors[k+3], colors[k+4] = color[1], color[2], color[3], hp
        barsDirty = true
      end
    elseif unitInfo[id] and emptyFrame[id] ~= gameFrame then
      candidateCount = candidateCount + 1
      candidates[candidateCount] = id
    end
  end

  local function drawUnits()
    local dx, dy, dz = cx-scanX, cy-scanY, cz-scanZ
    local rebuild = candidateFrame ~= gameFrame or dx*dx + dy*dy + dz*dz > cameraMargin*cameraMargin
    -- Keep only stacked bars and special states on the per-draw path.
    -- Compact in place, writing no further than the current read index.
    local pending = rebuild and visibleUnits or candidates
    local count = rebuild and #visibleUnits or candidateCount
    if rebuild then
      scanX, scanY, scanZ = cx, cy, cz
      candidateFrame, batchCount = gameFrame, 0
    end
    candidateCount = 0
    for i = 1, count do checkUnit(pending[i]) end

    if batchCount > 0 then
      if batchCount ~= uploadedCount then
        for i = #ids, batchCount+1, -1 do ids[i] = nil end
        ensureBatch(batchCount)
        uploadedCount, idsDirty, barsDirty = batchCount, true, true
      end
      if idsDirty then
        barVBO:InstanceDataFromUnitIDs(ids, 0)
        idsDirty = false
      end
      if barsDirty then
        barVBO:Upload(params, 1, 0, 1, 2*batchCount)
        barVBO:Upload(colors, 2, 0, 1, 4*batchCount)
        barsDirty = false
      end
      if labelAtlas then gl.Texture(0, labelAtlas) end
      gl.UseShader(batchShader)
      barVAO:DrawArrays(GL.POINTS, batchCount)
      if labelAtlas then gl.Texture(0, false) end
      gl.UseShader(barShader or 0)
    end
  end

  local function drawFeatures()
    for i = 1, #visibleFeatures do
      local f = visibleFeatures[i]
      if f.emptyFrame ~= gameFrame then
        local dx, dy, dz = f.x - cx, f.y - cy, f.z - cz
        local dist = dx*dx + dy*dy + dz*dz
        if dist < maxFeatureDistance then DrawFeatureInfos(f, dist < maxFeatureInfoDistance) end
      end
    end
  end

  function widget:DrawWorld()
    if HighPing or IsGUIHidden() or (#visibleUnits == 0 and #visibleFeatures == 0) then return end
    cx, cy, cz = GetCameraPosition()
    local altitude = cy - GetSmoothMeshHeight(cx, cz)
    if altitude*altitude >= maxUnitDistance then return end

    if batchShader and labelAtlas == nil and #visibleUnits > 0 then initLabels() end
    glDepthMask(true)
    if barShader then gl.UseShader(barShader); glMyText(0) end
    drawUnits()
    if altitude*altitude < maxFeatureDistance then drawFeatures() end
    if barShader then gl.UseShader(0) end
    glDepthMask(false)
    DrawOverlays()
    glColor(1,1,1,1)
  end

  local GetGameFrame = Spring.GetGameFrame
  local GetVisibleUnits = Spring.GetVisibleUnits
  local GetVisibleFeatures = Spring.GetVisibleFeatures
  local GetFeatureDefID = Spring.GetFeatureDefID
  local GetFeaturePosition = Spring.GetFeaturePosition
  local GetFeatureResources = Spring.GetFeatureResources
  local sec, unitTime, featureTime = 0, 0, 0

  function widget:Update(dt)
    sec = sec + dt
    blink = (sec % 1) < 0.5
    gameFrame = GetGameFrame()
    if HighPing or IsGUIHidden() then return end
    unitTime, featureTime = unitTime + dt, featureTime + dt
    if unitTime <= 1/25 and featureTime <= 1/3 then return end

    -- DrawWorld can be idle with no visible objects. Use the current
    -- camera and terrain here so zooming back in always resumes scans.
    local x, y, z = GetCameraPosition()
    local altitude = y - GetSmoothMeshHeight(x, z)
    if unitTime > 1/25 then
      unitTime = 0
      if altitude*altitude < maxUnitDistance then
        local units = GetVisibleUnits(-1, nil, false)
        -- A visibility refresh often falls between two draws of the same
        -- tick. Only rebuild a current batch if its source list changed.
        if candidateFrame == gameFrame and #units == #visibleUnits then
          for i = 1, #units do
            if units[i] ~= visibleUnits[i] then candidateFrame = nil; break end
          end
        else
          candidateFrame = nil
        end
        visibleUnits = units
      end
    end
    if featureTime > 1/3 then
      featureTime = 0
      if altitude*altitude >= maxFeatureDistance then return end
      local ids = GetVisibleFeatures(-1, nil, false, false)
      local count = 0
      for i = 1, #ids do
        local id = ids[i]
        local def = GetFeatureDefID(id)
        if destructableFeature[def] and (drawnFeature[def] or (select(5, GetFeatureResources(id)) or 1) < 1) then
          local fx, fy, fz = GetFeaturePosition(id)
          if fx then
            count = count + 1
            local f = visibleFeatures[count] or {}
            f.x, f.y, f.z, f.id, f.defID, f.emptyFrame = fx, fy, fz, id, def, nil
            visibleFeatures[count] = f
          end
        end
      end
      for i = #visibleFeatures, count + 1, -1 do visibleFeatures[i] = nil end
    end
  end
end

function MorphUpdate(morphTable)
  UnitMorphs = morphTable
end

function MorphStart(unitID,morphDef)
  emptyFrame[unitID], candidateFrame = nil, nil
end

function MorphStop(unitID)
  UnitMorphs[unitID] = nil
end

function MorphFinished(unitID)
  UnitMorphs[unitID] = nil
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------