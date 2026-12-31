function gadget:GetInfo()
    return {
        name = "Start Resource Spots",
        desc = "Place configured map resources and optional team start deposits",
        author = "Tech Annihilation",
        layer = 1, -- after the commander spawner and the legacy Map Setup gadget
        enabled = true,
    }
end

local options = Spring.GetModOptions()
local configPath = "mapconfig/ta_resources.lua"
local dedicated = VFS.FileExists(configPath, VFS.MAP)
local mapGenerator = VFS.FileExists("luarules/gadgets/map_setup.lua", VFS.MAP)
    and VFS.FileExists("luarules/gadgets/include/mex_utilities.lua", VFS.MAP)
local legacy = mapGenerator and VFS.FileExists("luarules/gadgets/include/spot_discovery.lua", VFS.MAP)
local additional = options.mo_startspots and not mapGenerator
local managed = dedicated or additional or (legacy and options.mo_fogofwar)
if not managed and (not options.mo_fogofwar or legacy) then return false end

if not gadgetHandler:IsSyncedCode() then
    -- The fast shadow pass ignores ground depth. Cover the buried plumes with
    -- a shadow-only surface that remains below even the lowest visible terrain.
    local function floorQuad(y)
        gl.Vertex(-512, y, -512)
        gl.Vertex(-512, y, Game.mapSizeZ + 512)
        gl.Vertex(Game.mapSizeX + 512, y, Game.mapSizeZ + 512)
        gl.Vertex(Game.mapSizeX + 512, y, -512)
    end

    function gadget:DrawWorldShadow()
        if not SYNCED.taBuriedVents then return end
        local initial, _, current = Spring.GetGroundExtremes()
        gl.PushAttrib(GL.ENABLE_BIT + GL.DEPTH_BUFFER_BIT)
        gl.Culling(false)
        gl.DepthTest(true)
        gl.DepthMask(true)
        gl.BeginEnd(GL.QUADS, floorQuad, math.min(initial, current) - 16)
        gl.PopAttrib()
    end
    return
end

local vents = VFS.Include("luarules/gadgets/include/start_geothermal.lua")
-- Native vents can be outside the client's feature list before discovery.
-- Publish the positions once, then only signal actual additions or removals.
_G.taNativeVents, _G.taVentRevision = vents.native, 0
local function scanVents()
    for _, id in ipairs(Spring.GetAllFeatures()) do
        vents.register(id, options.mo_fogofwar)
    end
end

if not legacy then
    function gadget:FeatureCreated(id)
        vents.register(id, options.mo_fogofwar)
        if vents.native[id] then _G.taVentRevision = _G.taVentRevision + 1 end
    end

    function gadget:FeatureDestroyed(id)
        if vents.native[id] then
            vents.native[id] = nil
            _G.taVentRevision = _G.taVentRevision + 1
        end
    end
end

-- Maps without generated resources still need to hide native steam under fog.
if not managed then
    function gadget:Initialize()
        scanVents()
    end
    return
end

local metal = VFS.Include("luarules/gadgets/include/start_metal.lua")
local mapOptions = Spring.GetMapOptions()
local middle = tonumber(mapOptions.map_middlemexes) == 1
local layout
if dedicated then
    layout = VFS.Include(configPath, nil, VFS.MAP)
elseif legacy then
    -- Techno Lands 1.01 owns the physical layout. Import it for visibility and
    -- order validation without adding a second set of features or metal.
    layout = {
        metal = VFS.Include("luarules/configs/metalspots.lua", nil, VFS.MAP),
        geo = VFS.Include("luarules/configs/geovents.lua", nil, VFS.MAP),
    }
end

local state = {revision = 0, ready = false, dedicated = dedicated or legacy, scale = metal.scale}
local starts = {}
local fixed = {metal = {}, geo = {}}
local gaia = Spring.GetGaiaTeamID()
local teams = Spring.GetTeamList()
local size = Game.metalMapSquareSize
local mexCount = math.max(2, math.min(4, math.floor(options.mo_startmex or 4)))
local geoCount = math.max(0, math.min(2, math.floor(options.mo_startgeo or 2)))
local income = math.max(0.1, math.min(20, options.mo_startmetal or 4.7))
local patch = additional and not options.mo_greenfields and metal.makePatch(income)
local mexOffsets = {
    [2] = {{-160, -160}, {160, 160}},
    [3] = {{-160, -160}, {160, -160}, {0, 192}},
    [4] = {{-160, -160}, {-160, 160}, {160, 160}, {160, -160}},
}

local function loadFixed(restoring)
    if not layout then return end
    for i, spot in ipairs(layout.metal) do
        if not spot.middle or middle then
            spot.key = "mex_fixed_" .. i
            metal.original(spot, spot.m, not legacy and not restoring, false)
            if next(spot.cells) then fixed.metal[#fixed.metal + 1] = spot end
        end
    end
    for i, spot in ipairs(layout.geo) do
        if not spot.middle or middle then
            spot.key = "geo_fixed_" .. i
            if legacy or vents.place(spot) then fixed.geo[#fixed.geo + 1] = spot end
        end
    end
end

local function legacyStart(teamID, x, z, ready)
    local prefix = "tl_mex_" .. teamID .. "_"
    for i, offset in ipairs(mexOffsets[4]) do
        local spot = {teamID = teamID, key = prefix .. i, x = x + offset[1], z = z + offset[2]}
        metal.original(spot, tonumber(mapOptions.map_metal) or 4.7, false, not ready)
        if next(spot.cells) then state.metal[#state.metal + 1] = spot end
    end
    local n = tonumber(mapOptions.map_geonumber) or 2
    if n == 0 then return end
    local rings = math.ceil(n / 16)
    local angle = math.pi / n + math.pi / 2
    for i = 1, n do
        local radius = (n >= 5 and 340 or 90) + 80 * ((i - 1) % rings)
        state.geo[#state.geo + 1] = {
            teamID = teamID, key = "tl_geo_" .. teamID .. "_" .. i,
            x = x + math.cos(angle) * radius, z = z + math.sin(angle) * radius,
        }
        angle = angle + math.pi * 2 / n
    end
end

local function near(spots, x, z)
    for _, other in pairs(spots) do
        if (x - other.x)^2 + (z - other.z)^2 <= 64^2 then return true end
    end
    return false
end

-- Search nearby grid crossings when an existing spot occupies the preferred
-- position. Never replace a native metal cell or duplicate a geothermal vent.
local shifts = {{0, 0}, {-1, 0}, {1, 0}, {0, -1}, {0, 1},
                {-1, -1}, {1, 1}, {-1, 1}, {1, -1}}
local function placeNear(spot, x, z, reserved)
    local best = 0
    for _, shift in ipairs(shifts) do
        local sx, sz = x + shift[1] * 80, z + shift[2] * 80
        if reserved then
            sx, sz = math.floor(sx / size + 0.5) * size, math.floor(sz / size + 0.5) * size
        end
        if sx >= 32 and sx <= Game.mapSizeX - 32 and sz >= 32 and sz <= Game.mapSizeZ - 32
           and not near(vents.native, sx, sz) and not near(state.geo, sx, sz)
           and not near(state.metal, sx, sz) then
            if not reserved then
                spot.x, spot.z = sx, sz
                return vents.place(spot)
            end
            local cells, count = metal.plan(patch, sx, sz, reserved)
            if cells and count > best then
                spot.x, spot.z, spot.cells, best = sx, sz, cells, count
                if best == patch.count then break end
            end
        end
    end
    if not spot.cells then return false end
    for cell in pairs(spot.cells) do reserved[cell] = true end
    return true
end

local function addStart(teamID, x, z, reserved, ready, restoring)
    -- Move the entire formation inland on edge starts, preserving its spacing.
    local border = patch and (mexCount == 3 and 224 or 192) or 122
    x = math.max(border, math.min(x, Game.mapSizeX - border))
    z = math.max(border, math.min(z, Game.mapSizeZ - border))
    for i = 1, geoCount do
        local spot = {teamID = teamID, key = "geo_" .. teamID .. "_" .. i}
        local dx = geoCount == 1 and 0 or (i == 1 and -90 or 90)
        if placeNear(spot, x + dx, z - (geoCount == 1 and 90 or 0)) then
            state.geo[#state.geo + 1] = spot
        end
    end
    if not patch then return end
    for i, offset in ipairs(mexOffsets[mexCount]) do
        local spot = {teamID = teamID, key = "mex_" .. teamID .. "_" .. i}
        if restoring then
            if metal.restore(spot) then state.metal[#state.metal + 1] = spot end
        elseif placeNear(spot, x + offset[1], z + offset[2], reserved) then
            if ready then metal.commit(spot) end
            state.metal[#state.metal + 1] = spot
        end
    end
end

local function rebuild(ready, restoring)
    state.metal, state.geo = {}, {}
    for i, spot in ipairs(fixed.metal) do state.metal[i] = spot end
    for i, spot in ipairs(fixed.geo) do state.geo[i] = spot end
    local reserved = {}
    for _, teamID in ipairs(teams) do
        local start = starts[teamID]
        if start then
            if legacy then
                legacyStart(teamID, start.x, start.z, ready)
            elseif additional then
                addStart(teamID, start.x, start.z, reserved, ready, restoring)
            end
        end
    end
    if not legacy then
        local active = {}
        for _, spot in ipairs(state.geo) do active[spot.key] = true end
        vents.removeUnused(active)
    end
    state.ready = ready
    state.revision = state.revision + 1
    GG.startResources, _G.startResources = state, state
    _G.startResourcesRevision = state.revision
end

local function setStart(teamID, x, z)
    if teamID == gaia or not x or not z or x <= 0 or z <= 0 then return false end
    local old = starts[teamID]
    if old and old.x == x and old.z == z then return false end
    starts[teamID] = {x = x, z = z}
    if not legacy then
        Spring.SetTeamRulesParam(teamID, "ta_resource_x", x)
        Spring.SetTeamRulesParam(teamID, "ta_resource_z", z)
    end
    return true
end

local function savedStart(teamID)
    local prefix = legacy and "tl_resource_" or "ta_resource_"
    return Spring.GetTeamRulesParam(teamID, prefix .. "x"), Spring.GetTeamRulesParam(teamID, prefix .. "z")
end

function gadget:Initialize()
    if not legacy then scanVents() end
    local ready = Spring.GetGameRulesParam(legacy and "tl_resources_ready" or "ta_resources_ready") == 1
    loadFixed(ready)
    if additional or legacy then
        for _, teamID in ipairs(teams) do
            local x, z = savedStart(teamID)
            if additional and not ready and not x and Game.startPosType ~= 2 then
                local sx, _, sz, valid = Spring.GetTeamStartPosition(teamID)
                if valid ~= false then x, z = sx, sz end
            end
            setStart(teamID, x, z)
        end
    end
    rebuild(ready, ready)
end

function gadget:AllowStartPosition(playerID, teamID, readyState, x, y, z)
    if not state.ready and (additional or legacy) then
        if legacy then
            x, z = savedStart(teamID)
        elseif readyState == 2 and starts[teamID] then
            return true
        end
        if setStart(teamID, x, z) then rebuild(false, false) end
    end
    return true
end

function gadget:GameStart()
    if state.ready then return end
    if additional or legacy then
        for _, teamID in ipairs(teams) do
            if teamID ~= gaia then
                if legacy then
                    setStart(teamID, savedStart(teamID))
                else
                    local spawn = GG.teamStartPoints and GG.teamStartPoints[teamID]
                    if spawn then
                        setStart(teamID, spawn[1], spawn[3])
                    else
                        local x, _, z, valid = Spring.GetTeamStartPosition(teamID)
                        if valid ~= false then setStart(teamID, x, z) end
                    end
                end
            end
        end
    end
    rebuild(true, false)
    if not legacy then Spring.SetGameRulesParam("ta_resources_ready", 1) end
end
