-- $Id: lups_napalm.lua 3171 2008-11-06 09:06:29Z det $

function gadget:GetInfo()
  return {
    name      = "Napalm and More",
    desc      = "",
    author    = "jK ,made ugly by nixtux",
    date      = "Sep. 2008",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true,
  }
end

local FIRE, GAS, TELEPORT = 1, 2, 3

if gadgetHandler:IsSyncedCode() then
  local weaponEffects = {}
  local function watch(effect, names)
    for i = 1, #names do
      local weapon = WeaponDefNames[names[i]]
      if weapon then
        weaponEffects[weapon.id] = effect
        Script.SetWatchExplosion(weapon.id, true)
      end
    end
  end

  watch(FIRE, {
    "tllhtml_tll_rockets2", "corhurc_coradvbomb", "corshad_corebomb",
    "corfiend_arm_carpet_bomb", "corraven_exp_heavyrocket",
    "corraven1_exp_heavyrocket1", "corsb_seaadvbomb",
  })
  watch(GAS, {"tllabomber_coradvbomb", "tllbomber_tllbomb"})
  watch(TELEPORT, {
    "armcom_teleport", "tllcom_teleport", "corcom_teleport", "talon_com_teleport",
    "armcom_teleport_blue", "tllcom_teleport_blue", "corcom_teleport_blue", "talon_com_teleport_blue",
    "armcom_teleport_yellow", "tllcom_teleport_yellow", "corcom_teleport_yellow", "talon_com_teleport_yellow",
  })

  function gadget:Explosion(weaponID, px, py, pz)
    -- Other gadgets also watch weapons on this Lua handle.
    local effect = weaponEffects[weaponID]
    if effect then
      SendToUnsynced("napalm_Explosion", effect, px, py, pz)
    end
    return false
  end

  function gadget:RecvLuaMsg(msg, id)
    if msg == "lups shutdown" or msg == "lups running" then
      SendToUnsynced("napalm_Toggle", msg == "lups running", id)
    end
  end
else
  local napalmFX = {
    colormap        = { {0, 0, 0, 0.01}, {0.75, 0.75, 0.9, 0.02}, {0.45, 0.2, 0.3, 0.1}, {0.4, 0.16, 0.1, 0.12}, {0.3, 0.15, 0.01, 0.15},  {0.3, 0.15, 0.01, 0.15}, {0.3, 0.15, 0.01, 0.15}, {0.1, 0.035, 0.01, 0.1}, {0, 0, 0, 0.01} },
    count           = 4,
    life            = 100,
    lifeSpread      = 40,
    emitVector      = {0,1,0},
    emitRotSpread   = 90,
    force           = {0,0.3,0},

    partpos         = "r*sin(alpha),0,r*cos(alpha) | r=rand()*15, alpha=rand()*2*pi",
    priority        = 2,
    rotSpeed        = 0.25,
    rotSpeedSpread  = -0.5,
    rotSpread       = 360,
    rotExp          = 1.5,

    speed           = 0.225,
    speedSpread     = 0.05,
    speedExp        = 7,

    size            = 35,
    sizeSpread      = 10,
    sizeGrowth      = 0.15,
    sizeExp         = 2.5,

    layer           = 1,
    texture         = "bitmaps/GPL/flame.png",
  }

  local mustardFX = {
    colormap        = { {0.2, 0.45, 0.3, 0.1}, {0.2, 0.45, 0.3, 0.1}, {0.2, 0.45, 0.3, 0.1}, {0.16, 0.4, 0.1, 0.12}, {0.13, 0.3, 0.01, 0.15},  {0.13, 0.4, 0.01, 0.15}, {0.13, 0.5, 0.01, 0.15}, {0.1, 0.035, 0.01, 0.1}, {0, 0, 0, 0.01} },
    count           = 4,
    life            = 100,
    lifeSpread      = 40,
    emitVector      = {0,1,0},
    emitRotSpread   = 90,
    force           = {0,0.3,0},

    partpos         = "r*sin(alpha),0,r*cos(alpha) | r=rand()*15, alpha=rand()*2*pi",
    priority        = 2,

    rotSpeed        = 0.25,
    rotSpeedSpread  = -0.5,
    rotSpread       = 360,
    rotExp          = 1.5,

    speed           = 0.225,
    speedSpread     = 0.05,
    speedExp        = 7,

    size            = 35,
    sizeSpread      = 10,
    sizeGrowth      = 0.15,
    sizeExp         = 2.5,

    layer           = 1,
    texture         = "bitmaps/mustard.png",
  }

  local heatFX = {
    count         = 1,
    emitVector    = {0,1,0},
    emitRotSpread = 60,
    force         = {0,0.5,0},
    priority      = 1,

    life          = 140,
    lifeSpread    = 50,

    speed           = 0.25,
    speedSpread     = 0.25,
    speedExp        = 7,

    size            = 100,
    sizeSpread      = 40,
    sizeGrowth      = 0.3,
    sizeExp         = 2.5,

    strength      = 0.75,
    scale         = 5.0,
    animSpeed     = 0.25,
    heat          = 6.5,

    texture       = "bitmaps/GPL/Lups/mynoise2.png",
  }

  local distortFX = {
    count         = 1,
    emitVector    = {0,1,0},
    emitRotSpread = 60,
    force         = {0,0.5,0},
    priority      = 1,

    life          = 1,
    lifeSpread    = 40,

    speed           = 0.25,
    speedSpread     = 0.25,
    speedExp        = 7,

    size            = 150,
    sizeSpread      = 40,
    sizeGrowth      = 0.3,
    sizeExp         = 2.5,

    strength      = 1.0,
    scale         = 5.0,
    animSpeed     = 0.25,
    heat          = 12.5,

    texture       = "bitmaps/GPL/Lups/mynoise2.png",
  }

  local plumes = {[FIRE] = napalmFX, [GAS] = mustardFX}
  local heatEnabled = false

  local function Toggle(_, enable, playerID)
    if playerID == Spring.GetMyPlayerID() then
      heatEnabled = enable
    end
  end

  local function Explosion(_, effect, x, y, z)
    local lups = GG.Lups
    if not lups then return end

    local plume = plumes[effect]
    local heat = heatEnabled and lups.DistortionsEnabled()
    if not plume and not heat then return end

    -- The particle classes copy their options, including the position.
    local pos = {x, y, z}
    if plume then
      plume.pos = pos
      lups.AddParticles("SimpleParticles2", plume)
    end
    if heat then
      local fx = effect == TELEPORT and distortFX or heatFX
      fx.pos = pos
      lups.AddParticles("JitterParticles2", fx)
    end
  end

  function gadget:Initialize()
    gadgetHandler:AddSyncAction("napalm_Toggle", Toggle)
    gadgetHandler:AddSyncAction("napalm_Explosion", Explosion)
  end

  function gadget:Shutdown()
    gadgetHandler:RemoveSyncAction("napalm_Toggle")
    gadgetHandler:RemoveSyncAction("napalm_Explosion")
  end
end
