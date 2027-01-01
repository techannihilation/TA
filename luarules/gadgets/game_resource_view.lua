function gadget:GetInfo()
    return {
        name = "Resource visibility",
        desc = "Share the discovered resource layout between F4 and the build UI",
        layer = 50,
        enabled = true,
    }
end

local options = Spring.GetModOptions()
local fog = options.mo_fogofwar
local dedicated = VFS.FileExists("mapconfig/ta_resources.lua", VFS.MAP)
if not (fog or dedicated or options.mo_startspots) then return false end

-- Even without terrain fog, a player's extra resources must not announce
-- their starting location. Remember individual sightings per lobby alliance.
if gadgetHandler:IsSyncedCode() then
    if fog then return false end
    local pending = {}
    local function prepare()
        local layout = GG.startResources
        if not layout or not layout.ready then return end
        local gaia = Spring.GetGaiaTeamID()
        for _, ally in ipairs(Spring.GetAllyTeamList()) do
            local team = Spring.GetTeamList(ally)[1]
            if team and team ~= gaia then
                local unseen = {}
                for _, list in ipairs({layout.metal, layout.geo}) do
                    for _, spot in ipairs(list) do
                        if spot.teamID and Spring.GetTeamAllyTeamID(spot.teamID) ~= ally
                            and not Spring.GetTeamRulesParam(team, "ta_seen_" .. spot.key) then
                            unseen[#unseen+1] = spot
                        end
                    end
                end
                if #unseen > 0 then pending[ally] = {team = team, spots = unseen} end
            end
        end
    end

    function gadget:Initialize()
        if Spring.GetGameFrame() > 0 then prepare() end
    end

    function gadget:GameStart()
        prepare()
    end

    function gadget:GameFramePost()
        for ally, view in pairs(pending) do
            local spots, changed = view.spots, false
            for i = #spots, 1, -1 do
                local spot = spots[i]
                if Spring.IsPosInLos(spot.x, 0, spot.z, ally) then
                    Spring.SetTeamRulesParam(view.team, "ta_seen_" .. spot.key, 1)
                    spots[i], changed = spots[#spots], true
                    spots[#spots] = nil
                end
            end
            if changed then SendToUnsynced("TAResourceDiscovery", ally) end
            if #spots == 0 then pending[ally] = nil end
        end
    end
    return
end

local width, height = Spring.GetMetalMapSize()
local texture, layout
local previous, previousTeam, previousAlly, previousFull, previousGrid
local native, ventRevision = {}, nil
local visibility, known, dirty = {}, nil, true

local function changed(_, ally)
    if ally == Spring.GetMyAllyTeamID() then dirty = true end
end

function gadget:Initialize()
    gadgetHandler:AddSyncAction("TAResourceDiscovery", changed)
    Spring.SetConfigInt("TAResourceDisplay", fog and 2 or 1, true)
end

function gadget:Shutdown()
    gadgetHandler:RemoveSyncAction("TAResourceDiscovery")
    Spring.SetConfigInt("TAResourceDisplay", 0, true)
    if texture then
        gl.PublishTexture("taDeposits", nil)
        gl.DeleteTexture(texture)
    end
end

-- R stores the visible metal. G marks managed cells, including those whose
-- real engine amounts must be masked until discovered. B grants native metal
-- inside the exact start rectangle, which may cut across a ground LOS cell.
local function drawCells()
    gl.PushAttrib(GL.ENABLE_BIT + GL.COLOR_BUFFER_BIT + GL.CURRENT_BIT + GL.TEXTURE_BIT)
    gl.Blending(false)
    gl.DepthTest(false)
    gl.Texture(false)
    gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 0)
    gl.Translate(-1, -1, 0)
    gl.Scale(2 / width, 2 / height, 1)
    if fog and GG.Fog then
        local _, boxes = GG.Fog.GetGrid()
        local size = Game.metalMapSquareSize
        gl.Color(0, 0, 1, 1)
        for _, box in ipairs(boxes) do
            gl.Rect(box[1] / size, box[2] / size, box[3] / size, box[4] / size)
        end
    end
    if layout and layout.scale > 0 then
        for _, spot in ipairs(layout.metal) do
            for cell, amount in pairs(spot.cells) do
                local x, z = cell % width, math.floor(cell / width)
                gl.Color(visibility[spot.key] and amount / (255 * layout.scale) or 0, 1, 0, 1)
                gl.Rect(x, z, x + 1, z + 1)
            end
        end
    end
    gl.PopAttrib()
end

local function upload()
    if not gl.RenderToTexture then return end
    if not texture then
        texture = assert(gl.CreateTexture(width, height, {
            format = GL.RGBA8, fbo = true, min_filter = GL.NEAREST, mag_filter = GL.NEAREST,
            wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE,
        }))
        assert(gl.PublishTexture("taDeposits", texture))
    end
    gl.RenderToTexture(texture, drawCells)
end

local function updateVisibility(team, ally, full)
    for _, spot in ipairs(native) do
        local visible = not fog or (GG.Fog and GG.Fog.IsScouted(spot.x, spot.z)) or false
        if visibility[spot.key] ~= visible then
            visibility[spot.key], dirty = visible, true
        end
    end
    if not layout then return end
    local viewer = Spring.GetTeamList(ally)[1]
    for _, list in ipairs({layout.metal, layout.geo}) do
        for _, spot in ipairs(list) do
            local owner = spot.teamID
            local visible = (full and (not fog or owner ~= nil)) or owner == team or
                (owner and (layout.ready or not fog) and Spring.GetTeamAllyTeamID(owner) == ally)
            if not visible then
                if fog and spot.cells then
                    visible = GG.Fog and GG.Fog.IsMetalKnown(spot.x, spot.z, owner)
                elseif fog then
                    visible = GG.Fog and GG.Fog.IsScouted(spot.x, spot.z)
                else
                    visible = not owner or (viewer and Spring.GetTeamRulesParam(viewer, "ta_seen_" .. spot.key))
                end
            end
            visible = not not visible
            if visibility[spot.key] ~= visible then
                visibility[spot.key], dirty = visible, true
            end
        end
    end
end

local function filter(list, blocked)
    local result = {}
    for _, spot in ipairs(list) do
        -- SYNCED values are read-only proxies. Copy only fields LuaUI needs.
        if visibility[spot.key] then
            local item = {x = spot.x, z = spot.z, key = spot.key, teamID = spot.teamID, native = spot.native}
            if spot.cells then
                item.cells = {}
                for index, value in pairs(spot.cells) do item.cells[index] = value end
            end
            result[#result + 1] = item
        elseif blocked then
            for index in pairs(spot.cells) do blocked[index] = true end
        end
    end
    return result
end

function gadget:DrawGenesis()
    local revision = SYNCED.startResourcesRevision
    local team, ally = Spring.GetMyTeamID(), Spring.GetMyAllyTeamID()
    local _, full = Spring.GetSpectatingState()
    local grid = GG.Fog and GG.Fog.Revision()
    local requested = Script.LuaUI("TAResourceRequest")
    if ventRevision ~= SYNCED.taVentRevision then
        ventRevision, native, dirty = SYNCED.taVentRevision, {}, true
        for id, spot in pairs(SYNCED.taNativeVents or {}) do
            native[#native + 1] = {key = "native_" .. id, x = spot.x, z = spot.z, native = true}
        end
    end
    if revision ~= previous then
        previous, layout, visibility, dirty = revision, SYNCED.startResources, {}, true
    end
    if previousTeam ~= team or previousAlly ~= ally or previousFull ~= full then
        previousTeam, previousAlly, previousFull, dirty = team, ally, full, true
    end
    if dirty or previousGrid ~= grid then
        previousGrid = grid
        updateVisibility(team, ally, full)
    end
    if not dirty and not requested then return end
    if dirty then
        dirty = false
        local blocked = {}
        known = {
            blocked = blocked,
            metal = layout and filter(layout.metal, blocked) or {},
            geo = layout and filter(layout.geo) or {},
            ready = layout and layout.ready or Spring.GetGameFrame() > 0,
            dedicated = layout and layout.dedicated or false,
            revision = revision,
        }
        for _, spot in ipairs(filter(native)) do
            known.geo[#known.geo + 1] = spot
        end
        upload()
    end
    if Script.LuaUI("TAResourceView") then Script.LuaUI.TAResourceView(known) end
end

local function patches(spots, textureName, radius)
    -- The M and G stencils normally pick up their background from the
    -- ground. Light the metal core and outline vents on undiscovered land.
    if fog and GG.Fog then
        -- Ground quads snap to terrain squares. Add one whole square
        -- to both edges of an opaque vent to keep the border centered.
        local inset = spots == known.metal and radius * 0.32 or radius + Game.squareSize
        gl.Texture(false)
        if spots == known.metal then gl.Color(0.18, 0.94, 0.69, 1)
        else gl.Color(0.96, 0.72, 0.17, 0.8) end
        for _, spot in ipairs(spots) do
            local x, z = spot.x, spot.z
            if spot.teamID and not GG.Fog.IsScouted(x, z) then
                gl.DrawGroundQuad(x-inset, z-inset, x+inset, z+inset, false)
            end
        end
        gl.Color(1, 1, 1, 1)
    end
    gl.Texture(textureName)
    for _, spot in ipairs(spots) do
        if fog or not spot.native then
            local x, z = spot.x, spot.z
            gl.DrawGroundQuad(x-radius, z-radius, x+radius, z+radius, false, 0, 0, 1, 1)
        end
    end
end

function gadget:DrawWorld()
    if not known or (#known.metal == 0 and #known.geo == 0) then return end
    gl.PushAttrib(GL.ENABLE_BIT + GL.COLOR_BUFFER_BIT + GL.CURRENT_BIT + GL.TEXTURE_BIT
        + GL.DEPTH_BUFFER_BIT + GL.POLYGON_BIT)
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
    gl.DepthMask(false)
    gl.DepthTest(true)
    gl.PolygonOffset(-2, -2)
    gl.Color(1, 1, 1, 1)
    patches(known.metal, ":a:luaui/images/resources/mex.png", 50)
    patches(known.geo, ":a:luaui/images/resources/geo.png", 32.5)
    gl.PopAttrib()
end
