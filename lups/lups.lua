-- $Id: lups.lua 4099 2009-03-16 05:18:45Z jk $
---------------------------------------------------------------------------------------------
---------------------------------------------------------------------------------------------
--
--  file:    api_gfx_lups.lua
--  brief:   Lua Particle System
--  authors: jK
--  last updated: Jan. 2008
--
--  Copyright (C) 2007,2008.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
---------------------------------------------------------------------------------------------
---------------------------------------------------------------------------------------------


local function GetInfo()
  return {
    name      = "Lups",
    desc      = "Lua Particle System",
    author    = "jK",
    date      = "2008-2014",
    license   = "GNU GPL, v2 or later",
    layer     = 1000,
    api       = true,
    enabled   = true
  }
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

--// Error Log Handling

PRIO_MAJOR = 0
PRIO_ERROR = 1
PRIO_LESS  = 2

local errorLog = {}
local printErrorsAbove = PRIO_MAJOR
function print(priority,...)
  local errorMsg = ""
  for i=1,select('#',...) do
    errorMsg = errorMsg .. select(i,...)
  end
  errorLog[#errorLog+1] = {priority=priority,message=errorMsg}

  if (priority<=printErrorsAbove) then
    Spring.Echo(...)
  end
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--// locals

local push = table.insert
local pop  = table.remove
local StrToLower = string.lower

local pairs  = pairs
local ipairs = ipairs
local next   = next

local spGetUnitRadius        = Spring.GetUnitRadius
local spIsUnitVisible        = Spring.IsUnitVisible
local spIsSphereInView       = Spring.IsSphereInView
local spGetUnitLosState      = Spring.GetUnitLosState
local spGetUnitViewPosition  = Spring.GetUnitViewPosition
local spGetUnitDirection     = Spring.GetUnitDirection
local spGetHeadingFromVector = Spring.GetHeadingFromVector
local spGetUnitIsActive      = Spring.GetUnitIsActive
local spGetUnitRulesParam    = Spring.GetUnitRulesParam
local spGetGameFrame         = Spring.GetGameFrame
local spGetFrameTimeOffset   = Spring.GetFrameTimeOffset
local spGetUnitPieceList     = Spring.GetUnitPieceList
local spGetSpectatingState   = Spring.GetSpectatingState
local spGetLocalAllyTeamID   = Spring.GetLocalAllyTeamID
local scGetReadAllyTeam      = Script.GetReadAllyTeam
local spGetUnitPieceMap      = Spring.GetUnitPieceMap
local spValidUnitID          = Spring.ValidUnitID
local spGetUnitIsStunned     = Spring.GetUnitIsStunned
local spGetProjectilePosition = Spring.GetProjectilePosition
local spGetUnitVelocity      = Spring.GetUnitVelocity 

local glUnitPieceMatrix = gl.UnitPieceMatrix
local glPushMatrix      = gl.PushMatrix
local glPopMatrix       = gl.PopMatrix
local glTranslate       = gl.Translate
local glRotate          = gl.Rotate
local glScale           = gl.Scale
local glBlending        = gl.Blending
local glAlphaTest       = gl.AlphaTest
local glDepthTest       = gl.DepthTest
local glDepthMask       = gl.DepthMask
local glUnitMultMatrix  = gl.UnitMultMatrix
local glUnitPieceMultMatrix = gl.UnitPieceMultMatrix

local GL_GREATER = GL.GREATER
local GL_ONE     = GL.ONE
local GL_SRC_ALPHA = GL.SRC_ALPHA
local GL_ONE_MINUS_SRC_ALPHA = GL.ONE_MINUS_SRC_ALPHA

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

--// hardware capabilities
local GL_VENDOR   = 0x1F00
local GL_RENDERER = 0x1F01
local GL_VERSION  = 0x1F02

local glVendor   = gl.GetString(GL_VENDOR)
local glRenderer = (gl.GetString(GL_RENDERER)):lower()

isNvidia  = (glVendor:find("NVIDIA"))
isATI     = (glVendor:find("ATI "))
isMS      = (glVendor:find("Microsoft"))
isIntel   = (glVendor:find("Intel"))
canCTT    = (gl.CopyToTexture    ~= nil)
canFBO    = (gl.DeleteTextureFBO ~= nil)
canRTT    = (gl.RenderToTexture  ~= nil)
canShader = (gl.CreateShader     ~= nil)
canDistortions = false --// check Initialize()

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

--// widget/gadget handling
local handler = (widget and widgetHandler)or(gadgetHandler)
local GG      = (widget and WG)or(GG)
local VFSMODE = (widget and VFS.RAW_FIRST)or(VFS.ZIP_ONLY)

--// locations
local LUPS_LOCATION    = 'lups/'
local PCLASSES_DIRNAME = LUPS_LOCATION .. 'ParticleClasses/'
local HEADERS_DIRNAME  = LUPS_LOCATION .. 'headers/'

--// helpers
VFS.Include(LUPS_LOCATION .. 'loadconfig.lua',nil,VFSMODE)

--// load some headers
VFS.Include(HEADERS_DIRNAME .. 'general.lua',nil,VFSMODE)
VFS.Include(HEADERS_DIRNAME .. 'mathenv.lua',nil,VFSMODE)
VFS.Include(HEADERS_DIRNAME .. 'figures.lua',nil,VFSMODE)
VFS.Include(HEADERS_DIRNAME .. 'vectors.lua',nil,VFSMODE)
VFS.Include(HEADERS_DIRNAME .. 'hsl.lua',nil,VFSMODE)
VFS.Include(HEADERS_DIRNAME .. 'nanoupdate.lua',nil,VFSMODE)

--// workaround for broken UnitDraw() callin
local nilDispList


--// global function (fx classes can use it) for easier access to Lups.cfg
function GetLupsSetting(key, default)
  local value = LupsConfig[key]
  if (value~=nil) then
    return value
  else
    return default
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

--// some global vars (so the effects can use them)
vsx, vsy, vpx, vpy = Spring.GetViewGeometry() --// screen pos & view pos (view pos only unequal zero if dualscreen+minimapOnTheLeft) 
LocalAllyTeamID = 0
thisGameFrame   = 0
frameOffset     = 0
LupsConfig      = {}


local spActivateMaterial   = (Spring.UnitRendering and Spring.UnitRendering.ActivateMaterial) or function() end
local spDeactivateMaterial = (Spring.UnitRendering and Spring.UnitRendering.DeactivateMaterial) or function() end

local noDrawUnits = {}
function SetUnitLuaDraw(unitID,nodraw)
  if (nodraw) then
    noDrawUnits[unitID] = (noDrawUnits[unitID] or 0) + 1
    if (noDrawUnits[unitID]==1) then
      spActivateMaterial(unitID,1)
      for pieceID in ipairs(Spring.GetUnitPieceList(unitID) or {}) do
        Spring.UnitRendering.SetPieceList(unitID,1,pieceID,nilDispList)
      end
    end
  else
    noDrawUnits[unitID] = (noDrawUnits[unitID] or 0) - 1
    if (noDrawUnits[unitID]==0) then
      spDeactivateMaterial(unitID,1)
      noDrawUnits[unitID] = nil
    end
  end
end


local function DrawUnit(_,unitID,drawMode)
--[[
 drawMode:
  notDrawing     = 0,
  normalDraw     = 1,
  shadowDraw     = 2,
  reflectionDraw = 3,
  refractionDraw = 4
--]]

  if (drawMode==1)and(noDrawUnits[unitID]) then
    return true
  end
  return false
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local oldVsx,oldVsy = vsx-1,vsy-1

--// load particle classes
local fxClasses = {}
local DistortionClass

local files = VFS.DirList(PCLASSES_DIRNAME, "*.lua",VFSMODE)
for _,filename in ipairs(files) do
  local Class = VFS.Include(filename,nil,VFSMODE)
  if (Class) then
    if (Class.GetInfo) then
      Class.pi = Class.GetInfo()
      local sClassName = string.lower(Class.pi.name)
      if (fxClasses[sClassName]) then
        print(PRIO_LESS,'LUPS: duplicated particle class name "' .. sClassName .. '"')
      else
        fxClasses[sClassName] = Class
      end
    else
      print(PRIO_ERROR,'LUPS: "' .. Class .. '" is missing GetInfo() ')
    end
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

--// saves all particles
particles = {}
local particles = particles
local particlesCount = 0
local timedParticles = {}
local visibilityDirty = true

local RenderSequence = {}  --// mult-dim table with: [layer][partClass][unitID][fx]
-- Most scenes use only a few of the 101 possible layers. Build the sorted
-- index once as new layers appear, keeping the original numeric pass order.
local layers, opaqueLayers = {}, {}
local function registerLayer(list, index)
  if index < -50 or index > 50 or index % 1 ~= 0 then return end
  for i = 1, #list do
    if list[i] == index then return end
    if list[i] > index then push(list, i, index) return end
  end
  list[#list+1] = index
end

local effectsInDelay = {}  --// fxs which use the delay tag, and waiting for their spawn
local partIDCount = 0  --// increasing ID used to identify the particles

-- Sample the settings once per update for both the renderer and emitters.
local HIGH = 4
local function configuredQuality()
  return math.max(1, math.min(HIGH, Spring.GetConfigInt("LupsPriority", 3)))
end

local manualQuality = configuredQuality()
local quality = manualQuality
local fpsSamples, sampleIndex, nextSample = {}, 1, 0
local fpsSum, adaptiveLimit = 0, HIGH

local function UpdateQuality(frame)
  quality = configuredQuality()
  -- Release full-screen targets on a manual downgrade, but keep them during
  -- adaptive quality fluctuations to avoid repeated GPU allocations.
  if manualQuality == HIGH and quality < HIGH then
    for _, class in pairs(fxClasses) do
      if class.ReleaseDistortionTargets then class.ReleaseDistortionTargets() end
    end
  end
  manualQuality = quality
  if Spring.GetConfigInt("DynamicLups", 0) ~= 1 then
    if #fpsSamples > 0 then
      fpsSamples, sampleIndex, nextSample = {}, 1, 0
      fpsSum, adaptiveLimit = 0, HIGH
    end
    return
  end
  if frame >= nextSample then
    local fps = Spring.GetFPS()
    fpsSum = fpsSum - (fpsSamples[sampleIndex] or 0) + fps
    fpsSamples[sampleIndex] = fps
    sampleIndex = sampleIndex % 10 + 1
    -- Keep the original thresholds of 35, 40 and 45 FPS. Wait for a
    -- full sampling window so loading stalls do not churn unit effects.
    if #fpsSamples == 10 then
      adaptiveLimit = math.max(1, math.min(HIGH, math.floor(fpsSum / 50) - 5))
    end
    nextSample = frame + (adaptiveLimit < quality and 140 or 35)
  end
  quality = math.min(quality, adaptiveLimit)
end

local function GetQuality()
  return quality
end

-- Only called inside the active distortion pass.
function LupsDistortionSize()
  return DistortionClass.width, DistortionClass.height
end

function LupsDistortionsEnabled()
  return quality == HIGH and canDistortions
end

local function enabled(particleClass, options)
  -- Sound plays during creation and has no render pass.
  local priority = options.priority or (particleClass.pi.name == "Sound" and 1 or 3)
  return priority <= quality and (not particleClass.distortionOnly or LupsDistortionsEnabled())
end

local function IsEffectEnabled(class, options)
  local particleClass = fxClasses[StrToLower(class)]
  return particleClass and enabled(particleClass, options)
end

-- Cache immutable model piece indices, never a unit's animated transform.
local pieceMaps = {}

local function invalidateBatch(class, unitID, group)
  if class.InvalidateGroup then
    class.InvalidateGroup(unitID, group)
  else
    class.batchDirty = true
  end
  group.batchState = nil
end

function AddParticles(Class,Options,__id)
  if not Options then return -1 end
  local particleClass = fxClasses[StrToLower(Class)]
  if not particleClass then
    print(PRIO_LESS, "LUPS: unknown particle class ", Class)
    return -1
  end
  if not enabled(particleClass, Options) then return -1 end

  if Options.delay and Options.delay ~= 0 then
    partIDCount = partIDCount + 1
    local copy = {}
    CopyTable(copy, Options)
    copy.delay = nil
    effectsInDelay[#effectsInDelay+1] = {frame=thisGameFrame+Options.delay, class=Class, options=copy, id=partIDCount}
    return partIDCount
  end

  if (Options.unit)and(not spValidUnitID(Options.unit)) then
    print(PRIO_LESS,'LUPS->AddFX: unit is already dead/invalid "' .. Class .. '"');
    return -1;
  end

  if Options.unit and Options.piece then
    local defID = Spring.GetUnitDefID(Options.unit)
    if not defID then return -1 end
    local pieceMap = pieceMaps[defID]
    if not pieceMap then
      pieceMap = spGetUnitPieceMap(Options.unit)
      pieceMaps[defID] = pieceMap
    end
    Options.piecenum = pieceMap and pieceMap[Options.piece]
    if not Options.piecenum then
      print(PRIO_ERROR,"LUPS: unknown piece ", Options.piece, " on ", UnitDefs[defID].name)
      return -1
    end
  end

  local newParticles,reusedFxID = particleClass.Create(Options)
  if (newParticles) then
    particlesCount = particlesCount + 1
    visibilityDirty = true

    if (__id) then
      newParticles.id = __id
    else
      partIDCount = partIDCount+1
      newParticles.id = partIDCount
    end
    newParticles.priority = particleClass.distortionOnly and HIGH or newParticles.priority or 3
    particles[newParticles.id] = newParticles
    if newParticles.Update or newParticles.dieGameFrame ~= math.huge then
      timedParticles[newParticles.id] = newParticles
    end

    local space = ((not newParticles.worldspace) and newParticles.unit) or (-1)
    local layer = newParticles.layer
    if not RenderSequence[layer] then registerLayer(layers, layer) end
    if particleClass.BeginDrawOpaque then registerLayer(opaqueLayers, layer) end
    local fxTable = CreateSubTables(RenderSequence,{layer,particleClass,space})
    newParticles.fxTable = fxTable
    fxTable[#fxTable+1] = newParticles
    if particleClass.unordered then newParticles.slot = #fxTable end
    if particleClass.DrawLayer then fxTable.dirty = true end
    if particleClass.DrawBatch then
      invalidateBatch(particleClass, space, fxTable)
    end

    return newParticles.id;
  else
    if (reusedFxID) then
      return reusedFxID;
    else
      if (newParticles~=false) then
        print(PRIO_LESS,"LUPS->AddFX:FX creation failed");
      end
      return -1;
    end
  end
end


function AddParticlesArray(array)
  local class = ""
  for i=1,#array do
    local fxSettings = array[i]
    class = fxSettings.class
    fxSettings.class = nil
    AddParticles(class,fxSettings)
  end
end

function GetParticles(particlesID)
  return particles[particlesID]
end

function RemoveParticles(particlesID)
  local fx = particles[particlesID]
  if (fx) then
    local group = fx.fxTable
    visibilityDirty = true
    if fx.DrawLayer then group.dirty = true end
    if fx.DrawBatch then
      invalidateBatch(getmetatable(fx), (not fx.worldspace and fx.unit) or -1, group)
    end
    -- Additive trails can share a large world-space group. Swap-remove them
    -- in constant time while preserving the order of alpha-blended effects.
    if fx.unordered then
      local last = group[#group]
      group[fx.slot], last.slot = last, fx.slot
      group[#group] = nil
    else
      for i = 1, #group do
        if group[i] == fx then
          pop(group, i)
          break
        end
      end
    end
    fx:Destroy()
    if fx.lightID then
	  if WG and WG['lighteffects'] then
	    WG['lighteffects'].removeLight(fx.lightID)
	  end
	end
    timedParticles[particlesID] = nil
    particles[particlesID] = nil
    particlesCount = particlesCount-1;
    return
  else
    for i = 1, #effectsInDelay do
      if effectsInDelay[i].id == particlesID then
        pop(effectsInDelay, i)
        return
      end
    end
  end
end

function GetStats()
  local count   = particlesCount
  local effects = {}
  local layers  = 0

  for i=-50,50 do
    if (RenderSequence[i]) then
      local layer = RenderSequence[i];

      if (next(layer or {})) then layers=layers+1 end

      for partClass,Units in pairs(layer) do
        if (not effects[partClass.pi.name]) then
          effects[partClass.pi.name] = {0,0} --//[1]:=fx count  [2]:=part count
        end
        for unitID,UnitEffects in pairs(Units) do
          for _,fx in ipairs(UnitEffects) do
            effects[partClass.pi.name][1] = effects[partClass.pi.name][1] + 1
            effects[partClass.pi.name][2] = effects[partClass.pi.name][2] + (fx.count or 0)
            --count = count+1
          end
        end
      end
    end
  end

  return count,layers,effects
end


function HasParticleClass(ClassName)
  local Class = StrToLower(ClassName)
  return (fxClasses[Class] and true)or(false)
end


function GetErrorLog(minPriority)
  local messages = {}
  for i = 1, #errorLog do
    local entry = errorLog[i]
    if not minPriority or entry.priority <= minPriority then
      messages[#messages+1] = entry.message
    end
  end
  if #messages == 0 then return "" end
  return "Vendor:" .. glVendor .. "\nRenderer:" .. glRenderer ..
         "\ncanFBO:" .. tostring(canFBO) .. "\ncanRTT:" .. tostring(canRTT) ..
         "\ncanCTT:" .. tostring(canCTT) .. "\ncanShader:" .. tostring(canShader) ..
         "\n" .. table.concat(messages, "\n") .. "\n"
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local anyFXVisible = false
local anyDistortionsVisible = false
local view = {}
local jetRefraction = 1

-- Conservative upper bound on projected size for jets and reactor cores.
-- Use the highest terrain plus flight clearance to keep nearby effects intact.
local function projectedScale()
  if not view.y then return math.huge end
  local _, _, _, peak = Spring.GetGroundExtremes()
  local altitude = view.y - math.max(0, peak) - 512
  if altitude <= 0 then return math.huge end
  return vsy / (2 * altitude * math.tan(math.rad(view.vf) * 0.5))
end

function LupsJetRefraction()
  return jetRefraction
end

-- This Recoil query walks every render unit. Share its read-only result
-- between AirJet, ThundAirJet and EnergyGlow for the current draw only.
local changedFrame, changedIDs, subscribed
local function receiveChanges(ids)
  local lo, hi = Spring.GetDrawFrame()
  changedFrame, changedIDs = hi * 65536 + lo, ids
end

function LupsChangedUnits(frame)
  -- Subscribe only when a large batch actually uses the draw delta.
  -- With CUS disabled, a skipped update or a camera jump, query Recoil.
  if widget and not subscribed then
    subscribed = handler:RegisterGlobal("Lups_RenderChanges", receiveChanges)
  end
  if frame ~= changedFrame then
    changedIDs = Spring.GetRenderUnitsDrawFlagChanged()
    changedFrame = frame
  end
  return changedIDs
end

local function IsUnitPositionKnown(unitID)
  if LocalAllyTeamID < 0 then
    return true
  end
  local targetVisiblityState = Spring.GetUnitLosState(unitID, LocalAllyTeamID, true)
  if not targetVisiblityState then
    return false
  end
  local inLos = (targetVisiblityState == 15)
  if inLos then
    return true
  end
  local identified = (targetVisiblityState > 2)
  
  if not identified then
    return false
  end
  local unitDefID = Spring.GetUnitDefID(unitID)
  if not (unitDefID and UnitDefs[unitDefID]) then
    return false
  end
  return not Spring.Utilities.getMovetype(UnitDefs[unitDefID])
end

local function applyUnitTransform(unitID)
  if gadget and not IsUnitPositionKnown(unitID) then
    local x, y, z = Spring.GetUnitPosition(unitID)
    local a,b,c,d,e,f,g,h,i,j,k,l,_,_,_,w = Spring.GetUnitTransformMatrix(unitID)
    if a and x then
      gl.MultMatrix(a,b,c,d,e,f,g,h,i,j,k,l,x,y,z,w)
      return
    end
  end
  glUnitMultMatrix(unitID)
end

local function Draw(extension, layer)
  local classes = RenderSequence[layer]
  if not classes then return end
  local pass = "Draw"..extension

  for class, groups in pairs(classes) do
    local begin = class["Begin"..pass]
    if extension == "Distortion" and class.pi.jet and jetRefraction == 0 then begin = nil end
    if class.DrawLayer and pass == "Draw" then
      class.DrawLayer(groups, layer)
    elseif begin then
      -- A batch renderer returns only groups that still need individual draws.
      if class.DrawBatch then groups = class.DrawBatch(groups, extension, layer) end
      local draw = class[pass]
      local started = false
      for unitID, effects in pairs(groups) do
        -- Avoid shader binds, screen copies and matrix work for invisible groups.
        local transformed = false
        for i = 1, effects.visible and #effects or 0 do
          local fx = effects[i]
          if fx.visible then
            if not started then
              begin()
              started = true
            end
            if unitID > -1 then
              if not transformed then
                glPushMatrix()
                applyUnitTransform(unitID)
                transformed = true
              end
              if fx.piecenum then
                glPushMatrix()
                glUnitPieceMultMatrix(unitID, fx.piecenum)
                glScale(1, 1, -1)
                draw(fx)
                glPopMatrix()
              else
                draw(fx)
              end
            else
              glPushMatrix()
              if fx.projectile and not fx.worldspace then
                local x,y,z = spGetProjectilePosition(fx.projectile)
                if x then
                  glTranslate(x,y,z)
                  draw(fx)
                end
              else
                draw(fx)
              end
              glPopMatrix()
            end
          end
        end
        if transformed then glPopMatrix() end
      end
      if started then class["End"..pass]() end
    end
  end
end

local function DrawDistortionLayers()
  glBlending(GL_ONE,GL_ONE)

  for i = 1, #layers do Draw("Distortion", layers[i]) end

  glBlending(GL_SRC_ALPHA,GL_ONE_MINUS_SRC_ALPHA)
end

local function DrawParticlesOpaque()
  if ( not anyFXVisible ) then return end

  vsx, vsy, vpx, vpy = Spring.GetViewGeometry()
  if (vsx~=oldVsx)or(vsy~=oldVsy) then
    for _,partClass in pairs(fxClasses) do
      if partClass.ViewResize then partClass.ViewResize(vsx, vsy) end
    end
    oldVsx, oldVsy = vsx, vsy
    visibilityDirty = true -- Recompute projected jet size even while paused.
  end

  if #opaqueLayers == 0 then return end
  glDepthTest(true)
  glDepthMask(true)
  for i = 1, #opaqueLayers do Draw("Opaque", opaqueLayers[i]) end
  glDepthMask(false)
  glDepthTest(false)
end

local function DrawParticles()
  if ( not anyFXVisible ) then return end

  glDepthTest(true)

  --// Draw() (layers: -50 upto 0)
  local first = 1
  if layers[first] and layers[first] <= 0 then
    glAlphaTest(GL_GREATER, 0)
    while layers[first] and layers[first] <= 0 do
      Draw("", layers[first])
      first = first + 1
    end
    glAlphaTest(false)
  end

  --// DrawDistortion()
  if anyDistortionsVisible and LupsDistortionsEnabled() then
    DistortionClass.BeginDraw()
    gl.ActiveFBO(DistortionClass.fbo,DrawDistortionLayers)
    DistortionClass.EndDraw()
  end

  --// Draw() (layers: 1 upto 50)
  if first <= #layers then
    glAlphaTest(GL_GREATER, 0)
    for i = first, #layers do Draw("", layers[i]) end
    glAlphaTest(false)
  end
  glDepthTest(false)
end


local function DrawParticlesWater()
  if ( not anyFXVisible ) then return end

  glDepthTest(true)

  --// DrawOpaque()
  if #opaqueLayers > 0 then
    glDepthMask(true)
    for i = 1, #opaqueLayers do Draw("Opaque", opaqueLayers[i]) end
    glDepthMask(false)
  end

  --// Draw() (layers: -50 upto 50)
  glAlphaTest(GL_GREATER, 0)
  for i = 1, #layers do Draw("", layers[i]) end
  glAlphaTest(false)
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Unit activity

local activeUnit = {}
local activeUnitCheckTime = {}
local unitDrawStatus = {}
local unitDrawStatusCheckTime = {}
local ACTIVE_CHECK_PERIOD = 15

-- Spread refreshes of simultaneously spawned aircraft over the existing
-- polling period. The first lookup still reads the current state immediately.
local function nextStatusCheck(unitID)
  return thisGameFrame + ACTIVE_CHECK_PERIOD - (thisGameFrame - unitID) % ACTIVE_CHECK_PERIOD
end

local function GetUnitIsActive(unitID)
  local expires = activeUnitCheckTime[unitID]
  if expires and expires > thisGameFrame then
    return activeUnit[unitID]
  end
  activeUnitCheckTime[unitID] = nextStatusCheck(unitID)
  local active = spGetUnitIsActive(unitID)
  if active == nil then
    -- Enemy activation can be hidden. Approximate it from movement.
    local vx, _, vz = spGetUnitVelocity(unitID)
    active = vx ~= nil and (vx ~= 0 or vz ~= 0)
  end
  activeUnit[unitID] = active
  return activeUnit[unitID]
end

local function GetUnitDrawStatus(unitID)
  local expires = unitDrawStatusCheckTime[unitID]
  if expires and expires > thisGameFrame then
    return unitDrawStatus[unitID]
  end
  unitDrawStatusCheckTime[unitID] = nextStatusCheck(unitID)

  unitDrawStatus[unitID] = (spGetUnitRulesParam(unitID, "nolupsdraw") == 1) or spGetUnitIsStunned(unitID)
  return unitDrawStatus[unitID]
end

local function UpdateAllyTeamStatus()
  local spec, specFullView = spGetSpectatingState()
  if (specFullView) then
    LocalAllyTeamID = scGetReadAllyTeam() or 0
  else
    LocalAllyTeamID = spGetLocalAllyTeamID() or 0
  end
end

function IsPosInLos(x,y,z)
  return LocalAllyTeamID == Script.ALL_ACCESS_TEAM or (LocalAllyTeamID ~= Script.NO_ACCESS_TEAM and Spring.IsPosInLos(x,y,z, LocalAllyTeamID))
end

function IsPosInRadar(x,y,z)
  return LocalAllyTeamID == Script.ALL_ACCESS_TEAM or (LocalAllyTeamID ~= Script.NO_ACCESS_TEAM and Spring.IsPosInRadar(x,y,z, LocalAllyTeamID))
end

function IsPosInAirLos(x,y,z)
  return LocalAllyTeamID == Script.ALL_ACCESS_TEAM or (LocalAllyTeamID ~= Script.NO_ACCESS_TEAM and Spring.IsPosInAirLos(x,y,z, LocalAllyTeamID))
end

function GetUnitLosState(unitID)
  if LocalAllyTeamID == Script.ALL_ACCESS_TEAM then
    return true
  elseif LocalAllyTeamID == Script.NO_ACCESS_TEAM then
    return false
  end
  local losState = spGetUnitLosState(unitID, LocalAllyTeamID, true)
  return losState and (losState % 2 == 1) or false
end

local function IsUnitFXVisible(fx)
  if fx.onActive and not GetUnitIsActive(fx.unit) then return fx.alwaysVisible end
  if fx.alwaysVisible then return true end
  if fx.Visible then return fx:Visible() end
  local radius = (spGetUnitRadius(fx.unit) or 0) + 40 + (fx.radius or 0)
  return spIsUnitVisible(fx.unit, radius, fx.noIconDraw)
end

local function IsProjectileFXVisible(fx)
  if fx.alwaysVisible then
    return true
  elseif fx.Visible then
    return fx:Visible()
  else
    local proID = fx.projectile
    local x,y,z = Spring.GetProjectilePosition(proID)
    if (IsPosInLos(x,y,z)and (spIsSphereInView(x,y,z,(fx.radius or 200)+100)) ) then
      return true
    end
  end
end

local function IsWorldFXVisible(fx)
  if fx.alwaysVisible then
    return true
  elseif (fx.Visible) then
    return fx:Visible()
  elseif (fx.pos) then
    local pos = fx.pos
    if (IsPosInLos(pos[1],pos[2],pos[3]))and
      (spIsSphereInView(pos[1],pos[2],pos[3],(fx.radius or 200)+100))
    then
      return true
    end
  end
end


local visibleRemoveFX = {}
local function CreateVisibleFxList()
  local removeFX = visibleRemoveFX
  local removeCnt = 0

  -- Grouping by unit reuses the draw state for every emitter on the model.
  -- World-space effects can have different owners in the same group.
  for _, layer in pairs(RenderSequence) do
    for class, groups in pairs(layer) do
      local classVisible = false
      local groupVisibility = class.DrawBatch and class.GroupVisibility
      for unitID, group in pairs(groups) do
        local visibleGroup
        local blocked = unitID >= 0 and GetUnitDrawStatus(unitID)
        if groupVisibility and unitID >= 0 then
          local known
          visibleGroup, known = groupVisibility(class, unitID, group, blocked, quality, GetUnitIsActive)
          -- IsUnitVisible returns false for a valid hidden unit, and nil
          -- if the engine couldn't resolve it. Only revalidate the latter
          -- and groups that skipped the visibility check altogether.
          if not visibleGroup and not known and (not group[1] or not spValidUnitID(unitID)) then
            for i = 1, #group do
              removeCnt = removeCnt + 1
              removeFX[removeCnt] = group[i].id
            end
            groups[unitID], visibleGroup = nil, false
          end
        else
          group.visibleRadius, group.hiddenRadius = math.huge, -1
        end
        if visibleGroup == nil then
          visibleGroup = false
          for i = 1, #group do
            local fx = group[i]
            local visible = false
            if not blocked and fx.priority <= quality then
              if unitID >= 0 then
                visible = IsUnitFXVisible(fx)
              elseif (fx.unit or -1) >= 0 then
                visible = not GetUnitDrawStatus(fx.unit) and IsUnitFXVisible(fx)
              elseif (fx.projectile or -1) >= 0 then
                visible = IsProjectileFXVisible(fx)
              else
                visible = IsWorldFXVisible(fx)
                if not visible and fx.Valid and not fx:Valid() then
                  removeCnt = removeCnt + 1
                  removeFX[removeCnt] = fx.id
                end
              end
            end
            if (fx.visible or false) ~= (visible or false) then
              if class.DrawLayer then group.dirty = true end
              if class.batchChanges then
                class.batchChanges[unitID] = true
              elseif class.DrawBatch then
                class.batchDirty = true
              end
            end
            fx.visible = visible
            if visible then visibleGroup = true end
          end
        end
        group.visible = visibleGroup
        if visibleGroup then classVisible = true end
      end
      if classVisible then
        anyFXVisible = true
        if class.DrawEnergyLights then GG.Lups.DrawEnergyLights = class.DrawEnergyLights end
        if class.pi.distortion and (not class.pi.jet or jetRefraction > 0) then
          anyDistortionsVisible = true
        end
      end
    end
  end

  for i=1,removeCnt do
    RemoveParticles(removeFX[i])
    removeFX[i] = nil
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local invalidUnitRemoveFX = {}
local function CleanInvalidUnitFX()
  local removeFX = invalidUnitRemoveFX
  local removeCnt = 0

  for _, layer in pairs(RenderSequence) do
    for class, groups in pairs(layer) do
      if not (class.DrawBatch and class.GroupVisibility) then
        for unitID, group in pairs(groups) do
          if not group[1] or (unitID >= 0 and not spValidUnitID(unitID)) then
            for i = 1, #group do
              removeCnt = removeCnt + 1
              removeFX[removeCnt] = group[i].id
            end
            groups[unitID] = nil
          end
        end
      end
    end
  end

  for i=1,removeCnt do
    RemoveParticles(removeFX[i])
    removeFX[i] = nil
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

--// needed to allow to use RemoveParticles in :Update of the particleclasses
local fxRemoveList = {}
function BufferRemoveParticles(id)
	fxRemoveList[#fxRemoveList+1] = id
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local lastGameFrame = 0

local function GameFrame(_,n)
  thisGameFrame = n

  if particlesCount == 0 and not effectsInDelay[1] then return end

  --// create delayed FXs
  if (effectsInDelay[1]) then
    local cnt = 1
    for i=1,#effectsInDelay do
      local fx = effectsInDelay[i]
      if (fx.frame>thisGameFrame) then
        effectsInDelay[cnt]=fx
        cnt=cnt+1
      else
        AddParticles(fx.class,fx.options, fx.id)
      end
    end
    for i=cnt,#effectsInDelay do
      effectsInDelay[i] = nil
    end
  end

	--// cleanup FX from dead/invalid units
	CleanInvalidUnitFX()

	--// update FXs
  local framesToUpdate = thisGameFrame - lastGameFrame
	for _,partFx in pairs(timedParticles) do
    if (n>=partFx.dieGameFrame) then
      --// lifetime ended
      if (partFx.repeatEffect) then
        if (type(partFx.repeatEffect)=="number") then
          partFx.repeatEffect = partFx.repeatEffect - 1
          if (partFx.repeatEffect==1) then partFx.repeatEffect = nil end
        end
        if (partFx.ReInitialize) then
          partFx:ReInitialize()
        else
					partFx.dieGameFrame = partFx.dieGameFrame + partFx.life
				end
			else
				--// we can't remove items from a table we are iterating atm, so just buffer them and remove them later
				BufferRemoveParticles(partFx.id)
			end
		else
			--// update particles
      if (partFx.Update) then
        partFx:Update(framesToUpdate)
      end
		end
	end

	--// now we can remove particles
	if (#fxRemoveList>0) then
		for i=1,#fxRemoveList do
			RemoveParticles(fxRemoveList[i])
      fxRemoveList[i] = nil
    end
  end
end

-- Only unit effects may reuse visibility. Rules effects such as projectiles
-- can change between simulation ticks. GL4 still interpolates every draw.
local function reuseVisibility()
  local x,y,z = Spring.GetCameraPosition()
  local rx,ry,rz = Spring.GetCameraRotation()
  local vf,hf = Spring.GetCameraFOV()
  local icon = Spring.GetConfigInt("UnitIconDist", 0)
  if not visibilityDirty
      and rx == view.rx and ry == view.ry and rz == view.rz
      and vf == view.vf and hf == view.hf and icon == view.icon
      and view.team == LocalAllyTeamID and view.quality == quality then
    -- TA follows the terrain even during a horizontal pan. Measure the
    -- full displacement since the last scan and allow larger steps at altitude.
    local dx, dy, dz = x - view.x, y - view.y, z - view.z
    if dx == 0 and dy == 0 and dz == 0 then return true end
    local allowance = math.max(32, 0.12 * (view.y - 900))
    -- A simulation tick normally refreshes visibility first (30 Hz).
    -- Bound the delay at the screen edge during pause and slow motion.
    view.panTime = view.panTime + Spring.GetLastUpdateSeconds()
    if dx*dx + dy*dy + dz*dz <= allowance*allowance and view.panTime < 0.04 then return true end
  end
  view.x,view.y,view.z,view.rx,view.ry,view.rz = x,y,z,rx,ry,rz
  view.vf,view.hf,view.icon,view.team,view.quality = vf,hf,icon,LocalAllyTeamID,quality
  view.panTime = 0
  return false
end

-- DrawGenesis runs after Recoil refreshes icon flags and before world passes.
-- Reading them in LuaUI Update can leave a paused view stuck on old icons.
local function UpdateVisibility()
  if widget and reuseVisibility() then return end
  visibilityDirty = false
  anyFXVisible = false
  GG.Lups.DrawEnergyLights = nil
  anyDistortionsVisible = false
  if particlesCount > 0 then
    local scale = projectedScale()
    -- A typical 10-elmo nozzle fades from 4 pixels down to 2.
    jetRefraction = LupsDistortionsEnabled() and math.min(1, math.max(0, scale * 5 - 1)) or 0
    -- Hysteresis avoids repeatedly switching passes during small camera motions.
    GG.Lups.distantEnergy = scale < (GG.Lups.distantEnergy and 0.25 or 0.21)
    CreateVisibleFxList()
  end
end

local function Update()
  frameOffset = spGetFrameTimeOffset()
  local frame = spGetGameFrame()
  UpdateQuality(frame)
  UpdateAllyTeamStatus()
  if frame > lastGameFrame then
    GameFrame(nil, frame)
    lastGameFrame = frame
    visibilityDirty = true
  end
  if gadget then UpdateVisibility() end
end


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local function CheckParticleClassReq(pi, distortionOnly)
  return
    (canShader or (not pi.shader))and
    (canFBO or (not pi.fbo))and
    (canRTT or (not pi.rtt))and
    (canCTT or (not pi.ctt))and
    (canDistortions or not distortionOnly)and
    ((not isIntel) or (pi.intel~=0))and
    ((not isMS)  or (pi.ms~=0))
end


local function Initialize()
  thisGameFrame = spGetGameFrame()
  lastGameFrame = thisGameFrame
  LupsConfig = LoadConfig("./lups.cfg")
  UpdateAllyTeamStatus()

  --// set verbose level
  local showWarnings = LupsConfig.showwarnings
  if showWarnings then
    local t = type(showWarnings)
    if (t=="number") then
      printErrorsAbove = showWarnings
    elseif (t=="boolean") then
      printErrorsAbove = PRIO_LESS
    end
  end


  --// is distortion is supported?
  DistortionClass = fxClasses["postdistortion"]
  if DistortionClass then
    fxClasses["postdistortion"]=nil --// remove it from default classes
    local di = DistortionClass.pi
    if (di) and CheckParticleClassReq(di) then
      local fine = true
      if (DistortionClass.Initialize) then fine = DistortionClass.Initialize() end
      if (fine~=nil)and(fine==false) then
        print(PRIO_LESS,'LUPS: disabled Distortions');
        DistortionClass=nil
      end
    else
      print(PRIO_LESS,'LUPS: disabled Distortions');
      DistortionClass=nil
    end
  end
  canDistortions = (DistortionClass~=nil)


  --// get list of user disabled fx classes
  local disableFX = {}
  for i,v in pairs(LupsConfig.disablefx or {}) do
    disableFX[i:lower()]=v;
  end

  local linkBackupFXClasses = {}

  --// initialize particle classes
  for fxName,fxClass in pairs(fxClasses) do
    local fi = fxClass.pi
    -- Mixed classes such as AirJet and UnitJitter keep their normal pass.
    fxClass.distortionOnly = fi and fi.distortion and not fxClass.Draw and not fxClass.DrawOpaque
    if (not disableFX[fxName]) and (fi) and CheckParticleClassReq(fi, fxClass.distortionOnly) then
      local fine = true
      if (fxClass.Initialize) then fine = fxClass.Initialize() end
      if (fine~=nil)and(fine==false) then
        print(PRIO_LESS,'LUPS: "' .. fi.name .. '" FXClass removed (class requested it during initialization)');
        fxClasses[fxName]=nil
        if (fi.backup and fi.backup~="") then
          linkBackupFXClasses[fxName] = fi.backup:lower()
        end
        if (fxClass.Finalize) then fxClass.Finalize() end
      end
    else --// unload particle class (not supported by this computer)
      print(PRIO_LESS,'LUPS: "' .. fi.name .. '" FXClass removed (hardware doesn\'t support it)');
      fxClasses[fxName]=nil
      if (fi.backup and fi.backup~="") then
        linkBackupFXClasses[fxName] = fi.backup:lower()
      end
    end
  end

  if Spring.GetConfigInt("lupsenablerefraction", 0) ~= 1 then
    (gadgetHandler or widgetHandler):RemoveCallIn("DrawWorldRefraction")
    Spring.Echo("Lups Refraction Pass Disabled")
  end
  if Spring.GetConfigInt("lupsenablereflection", 0) ~= 1 then
    (gadgetHandler or widgetHandler):RemoveCallIn("DrawWorldReflection")
    Spring.Echo("Lups Reflection Pass Disabled")
  end

  --// link backup FXClasses
  for className,backupName in pairs(linkBackupFXClasses) do
    fxClasses[className]=fxClasses[backupName]
  end

  --// link Distortion Class
  fxClasses["postdistortion"]=DistortionClass

  --// update screen geometric
  --ViewResize(_,handler:GetViewSizes())

  --// make global
  GG.Lups = {}
  GG.Lups.GetStats          = GetStats
  GG.Lups.GetQuality        = GetQuality
  GG.Lups.DistortionsEnabled = LupsDistortionsEnabled
  GG.Lups.IsEffectEnabled   = IsEffectEnabled
  GG.Lups.GetErrorLog       = GetErrorLog
  GG.Lups.AddParticles      = AddParticles
  GG.Lups.GetParticles      = GetParticles
  GG.Lups.RemoveParticles   = RemoveParticles
  GG.Lups.AddParticlesArray = AddParticlesArray
  GG.Lups.HasParticleClass  = HasParticleClass
  GG.Lups.IsPosInLos        = IsPosInLos

  for fncname,fnc in pairs(GG.Lups) do
    handler:RegisterGlobal('Lups_'..fncname,fnc)
  end

  GG.Lups.Config = LupsConfig

  nilDispList = gl.CreateList(function() end)
end

local function Shutdown()
  if subscribed then handler:DeregisterGlobal("Lups_RenderChanges") end
  for fncname,fnc in pairs(GG.Lups) do
    handler:DeregisterGlobal('Lups_'..fncname)
  end
  GG.Lups = nil

  for _,fxClass in pairs(fxClasses) do
    if (fxClass.Finalize) then
      fxClass.Finalize()
    end
  end

  gl.DeleteList(nilDispList)
end
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local this = widget or gadget

this.GetInfo    = GetInfo
this.Initialize = Initialize
this.Shutdown   = Shutdown
this.DrawWorldPreUnit    = DrawParticlesOpaque
this.DrawWorld           = DrawParticles
this.DrawWorldReflection = DrawParticlesWater
this.DrawWorldRefraction = DrawParticlesWater
this.ViewResize = ViewResize
this.Update     = Update

-- A recycled unit ID must never inherit the old emitter's active/stun state.
function this:UnitDestroyed(unitID)
  if activeUnitCheckTime[unitID] then
    activeUnit[unitID], activeUnitCheckTime[unitID] = nil, nil
  end
  if unitDrawStatusCheckTime[unitID] then
    unitDrawStatus[unitID], unitDrawStatusCheckTime[unitID] = nil, nil
  end
end

if widget then
  this.DrawGenesis = UpdateVisibility
else
  this.DrawUnit = DrawUnit
end