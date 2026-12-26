-- TechA overrides for Recoil 2026.11.10
local options = Spring.GetModOptions()
local disableDecay = options.mo_nanoframedecay

return {
  construction = {
    constructionDecay = not (disableDecay == true or disableDecay == "true" or tonumber(disableDecay) == 1),
    constructionDecayTime = 9, -- Seconds since the last build progress.
  },

  reclaim = {
    multiReclaim = 1, -- Multiple builders can reclaim the same feature.
    reclaimMethod = 0, -- Return resources gradually.
  },

  capture = {
    energyCostFactor = 0.8,
  },

  flankingBonus = {
    defaultMin = tonumber(options.exp_flankdefaultmin) or 0.9,
    defaultMax = tonumber(options.exp_flankdefaultmax) or 1.9,
  },

  sensors = {
    los = {
      losMipLevel = 3,
      airMipLevel = 4,
      radarMipLevel = 3,
    },
  },

  guard = {
    -- Match the leader's velocity nearby and aim ahead when catching up.
    guardMovingProximityGoal = 100,
    guardMovingIntervalMultiplier = 2.13,
    guardInterceptionLimit = 128,
  },

  movement = {
    allowUnitCollisionOverlap = false,
    allowCrushingAlliedUnits = true,
    allowPushingEnemyUnits = true,
    allowHoverUnitStrafing = true,

    -- Update intervals in simulation frames.
    unitQuadPositionUpdateRate = 15,
    groundUnitCollisionAvoidanceUpdateRate = 15,
  },

  featureLOS = {
    featureVisibility = 2, -- Always show allied and Gaia features.
  },

  system = {
    LuaAllocLimit = 4095, -- MiB
    smoothMeshResDivider = 4,
    -- Leave quadFieldQuadSizeInElmos at 128 to match Recoil's Lua visibility queries.

    pathFinderSystem = 1, -- QTPFS
    pathFinderUpdateRateScale = 1,
    pfRepathDelayInFrames = 90,
    qtMaxNodesSearched = 4096,
    qtRefreshPathMinDist = 1024,
  },

  transportability = {
    transportShip = true,
    transportHover = true,
    targetableTransportedUnits = true,
  },

  experience = {
    experienceMult = tonumber(options.expscaleenabled) == 0 and 0 or 0.3,
    powerScale = 0,
    healthScale = 2.5,
    reloadScale = 1.25,
  },

  damage = {
    debris = 0,
  },
}
