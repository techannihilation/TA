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

  -- UnitDefs.weapons builds a Lua table on each read. Resolve active slots once.
  local flameSlots = {}
  local function flameSettings(unitDefID, weapon)
    local slots = flameSlots[unitDefID]
    if not slots then
      slots = {}
      flameSlots[unitDefID] = slots
    end
    local settings = slots[weapon]
    if not settings then
      local wd = WeaponDefs[UnitDefs[unitDefID].weapons[weapon].weaponDef]
      settings = {
        radius = wd.range + 150,
        life = wd.range * wd.duration / 5,
        speed = wd.projectilespeed * 30 / 50,
      }
      slots[weapon] = settings
    end
    return settings
  end

  local function FlameShot(_, unitID, unitDefID, weapon)
    local lups = GG.Lups
    if not lups or not lups.DistortionsEnabled() or Spring.IsUnitIcon(unitID) then return end

    local posx,posy,posz, dirx,diry,dirz = Spring.GetUnitWeaponVectors(unitID,weapon)
    if not posx then return end
    local count, gain = detail(unitID, posx,posy,posz)
    if not count then return end
    local settings = flameSettings(unitDefID, weapon)
    if not Spring.IsSphereInView(posx,posy,posz, settings.radius) then return end
    local speedx,speedy,speedz = Spring.GetUnitVelocity(unitID)
    if not speedx then return end
    lups.AddParticles("JitterParticles2", {
      priority = 4,
      count = count,
      strength = gain,
      life = settings.life,
      delaySpread = 25,
      force = {0,1.5,0},
      sourceVelocity = {speedx,speedy,speedz},
      pos = {posx,posy,posz},
      emitVector = {dirx,diry,dirz},
      emitRotSpread = 10,
      speed = settings.speed,
      speedExp = 1.5,
      size = 15,
      sizeGrowth = 5,
      scale = 1.5,
      heat = 2 * gain,
    })
  end

  function gadget:Initialize()
    gadgetHandler:AddSyncAction("flame_FlameShot", FlameShot)
  end

  function gadget:Shutdown()
    gadgetHandler:RemoveSyncAction("flame_FlameShot")
  end

end
