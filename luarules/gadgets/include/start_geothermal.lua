-- Recoil emits geothermal smoke even outside LOS. Keep the emitter below
-- the shadow floor while its radius still reaches the surface for build tests.
local emitterY = Spring.GetGroundExtremes() - 224
local owned, native = {}, {}
local creating = false

local function bury(id, x, z)
    Spring.SetFeatureMoveCtrl(id, true, 0, 0, 0, 0, 0, 0)
    Spring.SetFeatureMass(id, 1000000)
    Spring.SetFeaturePosition(id, x, emitterY, z, false)
    Spring.SetFeatureRadiusAndHeight(id, Spring.GetGroundHeight(x, z) - emitterY, 1)
    _G.taBuriedVents = true
end

local function register(id, hideNative)
    if creating then return end
    local def = FeatureDefs[Spring.GetFeatureDefID(id)]
    if not def or not def.geoThermal then return end
    local x, _, z = Spring.GetFeaturePosition(id)
    local key = Spring.GetFeatureRulesParam(id, "ta_vent")
    if key then
        owned[key] = id
    else
        native[id] = {x = x, z = z}
    end
    if key or hideNative then bury(id, x, z) end
end

local function place(spot)
    local id = owned[spot.key]
    if not id then
        creating = true
        id = Spring.CreateFeature("geovent", spot.x, emitterY, spot.z, 0,
            spot.teamID or Spring.GetGaiaTeamID())
        creating = false
        if not id then return false end
        owned[spot.key] = id
        Spring.SetFeatureRulesParam(id, "ta_vent", spot.key)
    end
    bury(id, spot.x, spot.z)
    spot.featureID = id
    return true
end

local function removeUnused(active)
    local keys = {}
    for key in pairs(owned) do
        if not active[key] then keys[#keys + 1] = key end
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local id = owned[key]
        -- Feature deletion is deferred while the game waits for deployment.
        Spring.SetFeaturePosition(id, 0, 10000, 0, false)
        Spring.DestroyFeature(id)
        owned[key] = nil
    end
end

return {register = register, place = place, removeUnused = removeUnused, native = native}
