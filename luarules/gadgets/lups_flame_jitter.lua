-- $Id: lups_flame_jitter.lua 3643 2009-01-03 03:00:52Z jk $
-------------------------------------------------------------------------------------
-------------------------------------------------------------------------------------

function gadget:GetInfo()
  return {
    name      = "Lups Flamethrower Jitter",
    desc      = "Flamethrower jitter FX with LUPS",
    author    = "jK",
    date      = "Apr, 2008",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true,  --  loaded by default?
  }
end

local MIN_EFFECT_INTERVAL = 20

if (gadgetHandler:IsSyncedCode()) then
-------------------------------------------------------------------------------------
-- -> SYNCED
-------------------------------------------------------------------------------------

  --// Speed-ups
  local SendToUnsynced = SendToUnsynced
  local flameonweaponDefID = {
    [UnitDefNames["corarbritator"].id] = 3,
    [UnitDefNames["cormkl"].id] = 10,
  }
  -------------------------------------------------------------------------------------
  -------------------------------------------------------------------------------------

  local thisGameFrame = 0
  local lastLupsSpawn = {}

  function FlameShot(unitID,unitDefID,_, weapon)
  	if flameonweaponDefID[unitDefID] then
  		weapon = flameonweaponDefID[unitDefID]
  	end
    lastLupsSpawn[unitID] = lastLupsSpawn[unitID] or {}
    if ( ((lastLupsSpawn[unitID][weapon] or 0) - thisGameFrame) <= -MIN_EFFECT_INTERVAL ) then
      lastLupsSpawn[unitID][weapon] = thisGameFrame
      SendToUnsynced("flame_FlameShot", unitID, unitDefID, weapon)
    end
  end

  GG.LUPS = GG.LUPS or {}
  GG.LUPS.FlameShot = FlameShot

  function gadget:UnitDestroyed(unitID)
    lastLupsSpawn[unitID] = nil
  end

  function gadget:GameFrame(n)
    thisGameFrame = n
  end

  -------------------------------------------------------------------------------------
  -------------------------------------------------------------------------------------

  function gadget:Initialize()
    gadgetHandler:RegisterGlobal("FlameShot",FlameShot)
    gadgetHandler:RegisterGlobal("FlameSetDir",FlameSetDir)
    gadgetHandler:RegisterGlobal("FlameSetFirePoint",FlameSetFirePoint)
  end

  function gadget:Shutdown()
    gadgetHandler:DeregisterGlobal("FlameShot")
    gadgetHandler:DeregisterGlobal("FlameSetDir")
    gadgetHandler:DeregisterGlobal("FlameSetFirePoint")
  end

else
-------------------------------------------------------------------------------------
-- -> UNSYNCED
-------------------------------------------------------------------------------------

  local particleCnt  = 1
  local particleList = {}

  -- Thin only the unsynced heat haze. Keep the actual flame, damage and
  -- synced message cadence independent of each player's camera.
  local viewFrame, cx, cy, cz, focalLength
  local shotIndex = {}
  local function detail(unitID, x, y, z)
    local frame = Spring.GetGameFrame()
    if frame ~= viewFrame then
      viewFrame = frame
      cx, cy, cz = Spring.GetCameraPosition()
      local _, height = Spring.GetViewGeometry()
      focalLength = height * 0.5 / math.tan(math.rad(Spring.GetCameraFOV()) * 0.5)
    end
    -- Approximate screen footprint of a 100-elmo plume. Stagger sparse
    -- samples across the army even when weapons fire on the same tick.
    local dx, dy, dz = x-cx, y-cy, z-cz
    local pixels = 100 * focalLength / math.max(1, math.sqrt(dx*dx+dy*dy+dz*dz))
    if pixels >= 64 then return 3, 1 end
    if pixels >= 32 then return 2, 1.2 end
    local stride = pixels >= 20 and 1 or (pixels >= 14 and 2 or 4)
    local index = (shotIndex[unitID] or unitID) + 1
    shotIndex[unitID] = index
    if index % stride == 0 then return 1, 1.6 end
  end

  function gadget:UnitDestroyed(unitID)
    shotIndex[unitID] = nil
  end

  local function FlameShot(_, unitID, unitDefID, weapon)
    local lups = GG.Lups
    if not lups or lups.GetQuality() < 2 or Spring.IsUnitIcon(unitID) then return end

    local posx,posy,posz, dirx,diry,dirz = Spring.GetUnitWeaponVectors(unitID,weapon)
    if not posx then return end
    local wd  = WeaponDefs[UnitDefs[unitDefID].weapons[weapon].weaponDef]
    local weaponRange = wd.range * wd.duration
    local weaponVelocity = wd.projectilespeed * 30

    local speedx,speedy,speedz = Spring.GetUnitVelocity(unitID)
    if not speedx then return end
    local partpos = "x*delay,y*delay,z*delay|x="..speedx..",y="..speedy..",z="..speedz

	local altFlameTexture = wd.customParams.altflametex	-- FIXME: more elegant solution when this is actually implemented (as in, one that doesn't rely on different unitdef)

    local count, gain
    if lups.DistortionsEnabled() and Spring.IsSphereInView(posx,posy,posz,wd.range + 150) then
      count, gain = detail(unitID, posx,posy,posz)
    end
    if count then
      particleList[particleCnt] = {
        class        = 'JitterParticles2',
        colormap     = { {1,1,1,1},{1,1,1,1} },
        count        = count,
        life         = weaponRange / 5,
        delaySpread  = 25,
        force        = {0,1.5,0},
        --forceExp     = 0.2,

        sourceVelocity = {speedx,speedy,speedz},
        pos          = {posx,posy,posz},
        priority     = 2,

        emitVector   = {dirx,diry,dirz},
        emitRotSpread= 10,

        speed        = weaponVelocity / 50,
        speedSpread  = 0,
        speedExp     = 1.5,

        size         = 15,
        sizeGrowth   = 5.0,

        scale        = 1.5,
        strength     = gain,
        heat         = 2 * gain,
      }
      particleCnt = particleCnt + 1
    end

    particleList[particleCnt] = {
      class        = 'SimpleParticles2',
      colormap     = { {1, 1, 1, 0.01},
                       {1, 1, 1, 0.01},
                       {0.75, 0.5, 0.5, 0.01},
                       {0.35, 0.15, 0.15, 0.25},
                       {0.1, 0.035, 0.01, 0.2},
                       {0, 0, 0, 0.01} },
      count        = 4, --4
      life         = weaponRange / 5.25,
      delaySpread  = 20,

      force        = {0,1,0},
      --forceExp     = 0.2,

      partpos      = partpos,
      pos          = {posx,posy,posz},
      priority     = 2,

      emitVector   = {dirx,diry,dirz},
      emitRotSpread= 8,

      rotSpeed     = 1,
      rotSpread    = 360,
      rotExp       = 9,

      speed        = weaponVelocity / 70,
      speedSpread  = 0,
      speedExp     = 1.5,

      size         = 2,
      sizeGrowth   = 4.0,
      sizeExp      = 0.7,

      --texture     = "bitmaps/smoke/smoke06.tga",
      texture     = altFlameTexture and "bitmaps/GPL/flame_alt.png" or "bitmaps/GPL/flame.png",
    }
    particleCnt = particleCnt + 1

    if lups.GetQuality() < 3 then return end
    particleList[particleCnt] = {
      class        = 'SimpleParticles2',
      colormap     = { {1, 1, 1, 0.01}, {0, 0, 0, 0.01} },
      count        = 7, --7
      --delay        = 20,
      life         = weaponRange / 16,
      lifeSpread   = 20,
      delaySpread  = 15,

      force        = {0,1,0},
      --forceExp     = 0.2,

      partpos      = partpos,
      pos          = {posx,posy,posz},

      emitVector   = {dirx,diry,dirz},
      emitRotSpread= 3,

      rotSpeed     = 1,
      rotSpread    = 360,
      rotExp       = 9,

      speed        = weaponVelocity / 50,
      speedSpread  = 0,

      size         = 3,
      sizeGrowth   = 5.0,
      sizeExp      = 0.5,

      --texture     = "bitmaps/smoke/smoke06.tga",
      texture     = altFlameTexture and "bitmaps/GPL/flame_alt.png" or "bitmaps/GPL/flame.png",
    }
    particleCnt = particleCnt + 1

  end

  function gadget:GameFrame()
    if (particleCnt>1) then
      if GG.Lups then GG.Lups.AddParticlesArray(particleList) end
      particleList = {}
      particleCnt  = 1
    end
  end

  -------------------------------------------------------------------------------------
  -------------------------------------------------------------------------------------

  function gadget:Initialize()
    gl.DeleteTexture("bitmaps/GPL/flame.png")
    gadgetHandler:AddSyncAction("flame_FlameShot", FlameShot)
  end

  function gadget:Shutdown()
    gadgetHandler:RemoveSyncAction("flame_FlameShot")
  end

end
