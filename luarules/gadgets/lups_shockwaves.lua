-- $Id: lups_shockwaves.lua 3171 2008-11-06 09:06:29Z det $

function gadget:GetInfo()
  return {
    name      = "Shockwaves",
    desc      = "",
    author    = "jK",
    date      = "Jan. 2008",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true
  }
end


if gadgetHandler:IsSyncedCode() then
  local waves = {}
  local names = {
    "armguard_armfixed_gun", "armguard_armfixed_gun_high", "armthund_armbomb",
    "armcybr_arm_pidr", "armsb_seaadvbomb", "armshock_shocker",
    "armfboy_arm_fatboy_notalaser", "tllhtml_tll_gauss2", "tlldemon_demonslayer_cannon",
  }

  for i = 1, #names do
    local weapon = WeaponDefNames[names[i]]
    if weapon then
      local params = weapon.customParams or {}
      waves[weapon.id] = {
        -- Recoil already converts the definition's diameter to a radius.
        radius = weapon.damageAreaOfEffect,
        life = 23 * (tonumber(params.lups_explodelife) or 1),
      }
      Script.SetWatchExplosion(weapon.id, true)
    end
  end

  function gadget:Explosion(weaponID, x, y, z)
    local wave = waves[weaponID]
    if wave then
      SendToUnsynced("lups_shockwave", x, y, z, wave.radius, wave.life)
    end
    return false
  end
else
  local function SpawnShockwave(_, x, y, z, radius, life)
    local lups = GG.Lups
    if not lups or not lups.DistortionsEnabled() then return end
    lups.AddParticles("ShockWave", {pos = {x, y, z}, radius = radius, life = life, priority = 4})
  end

  function gadget:Initialize()
    gadgetHandler:AddSyncAction("lups_shockwave", SpawnShockwave)
  end

  function gadget:Shutdown()
    gadgetHandler:RemoveSyncAction("lups_shockwave")
  end
end
