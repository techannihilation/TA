function widget:GetInfo()
    return {
        name = "Show Orders",
        desc = "Hold Shift + Meta to show allied orders and factory queues",
        author = "Niobium",
        version = 2.0,
        license = "GNU GPL, v2 or later",
        layer = 0,
        enabled = true,
    }
end

local ui = VFS.Include("LuaUI/Widgets/Include/Classic.lua")
local gpu = VFS.Include("LuaUI/Widgets/Include/ShowOrdersGL4.lua")
local forceMove = VFS.Include("LuaRules/Configs/customcmds.lua", nil, VFS.GAME).FORCE_MOVE
local gaia = Spring.GetGaiaTeamID()
local getCommand = Spring.GetUnitCurrentCommand
local addIcon = Spring.AddWorldIcon
local floor = math.floor
local columns, maxCells = 4, 8
local width, height, pitch, tileSize, border, fontSize
local active, rescan, allyTeam, fullView, inverted
local teams, pending, paths, native, factories, selected, watch
local pathsDirty, factoryDirty, atlasDirty, refreshIn, otaIcons
local atlasColumns, tiles = 0, {}
local markers, markerCount = {}, 0

-- Indices into the shader palette. Recoil keeps ownership of entire mixed
-- queues, including builds, target tracking in fog, area circles and waits.
local palette = {
    [CMD.MOVE] = 0, [CMD.FIGHT] = 1, [CMD.PATROL] = 2,
    [CMD.ATTACK] = 3, [CMD.MANUALFIRE] = 3, [forceMove] = 4,
}

-- nil means idle, false requests Recoil drawing, a table is a GL4 path.
local function readPath(id, factory)
    if Spring.GetUnitSelfDTime(id) then return false end
    if factory then
        -- A factory's WAIT icon comes from production, independently of its rally path.
        local head = Spring.GetFactoryCommands(id, 1)
        if head and head[1] and head[1].id == CMD.WAIT then return false end
    end
    local count = Spring.GetUnitCommandCount(id)
    if not count or count == 0 then return end
    local path = {}
    for i = 1, count do
        local cmd, _, tag, x, y, z = getCommand(id, i)
        if not palette[cmd] or not z then return false end
        if i == 1 and not factory and (cmd == CMD.PATROL or cmd == CMD.FIGHT) then
            path.tag = tag
        end
        if cmd == CMD.ATTACK or cmd == CMD.MANUALFIRE then
            y = Spring.GetGroundHeight(x, z) + 3
        elseif factory or cmd == forceMove then
            y = y + 3
        end
        local k = (i-1) * 4
        path[k+1], path[k+2], path[k+3], path[k+4] = cmd, x, y, z
    end
    local _, base, _, _, mid = Spring.GetUnitPosition(id, true)
    path.height = mid and mid - base or 0
    return path
end

local function updateUnit(id, team)
    local defID = teams[team] and Spring.GetUnitDefID(id)
    local factory = defID and UnitDefs[defID].isFactory
    if factory or factories[id] then
        factories[id] = factory and defID or nil
        factoryDirty = true
    end

    local path
    -- Shift already draws selected queues, unless queue inversion is enabled.
    if defID and (inverted or not Spring.IsUnitSelected(id)) then
        path = readPath(id, factory)
    end
    if paths[id] or path then pathsDirty = true end
    paths[id] = path or nil
    watch[id] = path and path.tag and path or nil
    native[id] = path == false or nil
end

local function uploadPaths()
    local batch = gpu.lines
    local ids, origins, destinations = batch.ids, batch.data, batch.dest
    local count, seen = 0, {}
    markerCount = 0
    for id, path in pairs(paths) do
        local x, y, z = 0, path.height, 0
        for i = 1, #path, 4 do
            local k = 4 * count
            origins[k+1], origins[k+2], origins[k+3], origins[k+4] = x, y, z, i == 1 and 1 or 0
            x, y, z = path[i+1], path[i+2], path[i+3]
            destinations[k+1], destinations[k+2], destinations[k+3], destinations[k+4] = x, y, z, palette[path[i]]
            count = count + 1
            ids[count] = id
            -- Collapse common destinations before submitting animated cursor icons.
            -- Check all coordinates so overlapping map keys never hide distinct orders.
            local key = z * Game.mapSizeX + x
            local prev = seen[key]
            if not prev or markers[prev] ~= path[i] or markers[prev+1] ~= x
                    or markers[prev+2] ~= y or markers[prev+3] ~= z then
                local j = markerCount * 4 + 1
                seen[key] = j
                markers[j], markers[j+1], markers[j+2], markers[j+3] = path[i], x, y, z
                markerCount = markerCount + 1
            end
        end
    end
    gpu.upload(batch, count)
    pathsDirty = false
end

-- Cache identical portraits and labels in a shared texture. Reprojecting
-- factories while panning or zooming needs no Lua screen-coordinate queries.
local function paintTiles(side, size)
    for i, tile in ipairs(tiles) do
        local x, y = (i-1) % side * size, floor((i-1) / side) * size
        if tile.repeating then
            gl.Color(0, 0, 0.5, 1)
            gl.Rect(x, y, x + size, y + size)
        end
        gl.Color(1, 1, 1, 1)
        ui.IconRect(ui.Icon(tile.defID), x + border, y + border, x + pitch, y + pitch)
        if tile.text then
            local labelSize = math.min(fontSize, (pitch - border - fontSize / 8) / gl.GetTextWidth(tile.text))
            gl.Text(tile.text, x + border + fontSize / 8, y + 2 * border, labelSize, "ob")
        end
    end
    gl.Color(1, 1, 1, 1)
end

local function refreshFactories()
    local batch = gpu.icons
    local ids, data = batch.ids, batch.data
    local lookup, unique, count = {}, 0, 0
    local repaint = atlasDirty or otaIcons ~= WG.OtaIcons
    local changed = factoryDirty

    local function add(id, cell, defID, text, repeating)
        local key = defID .. (repeating and "/" or ":") .. (text or "")
        local index = lookup[key]
        if not index then
            unique = unique + 1
            index = unique
            lookup[key] = index
            if not tiles[index] or tiles[index].key ~= key then
                tiles[index] = {key = key, defID = defID, text = text, repeating = repeating}
                repaint = true
            end
        end
        count = count + 1
        local k = (count - 1) * 3
        if ids[count] ~= id or data[k+3] ~= index - 1 then changed = true end
        ids[count] = id
        data[k+1], data[k+2], data[k+3] = cell % columns, floor(cell / columns), index - 1
    end

    for id, defID in pairs(factories) do
        local building, progress = Spring.GetUnitIsBeingBuilt(id)
        if progress then
            local _, _, _, repeating = Spring.GetUnitStates(id, false, true)
            local cell = 0
            if building then
                add(id, cell, defID, floor(progress * 100) .. "%", repeating)
                cell = 1
            end
            -- Recoil 2026.11.10 PackFactoryCounts starts its runs at index 2.
            -- One extra run lets the engine finish counting the last visible one.
            local groups = Spring.GetFactoryCounts(id, maxCells - cell + 1)
            if groups then
                for i = 2, maxCells - cell + 1 do
                    if not groups[i] then break end
                    local unitDef, amount = next(groups[i])
                    add(id, cell, unitDef, amount > 1 and tostring(amount) or nil, repeating)
                    cell = cell + 1
                end
            end
            if cell == 0 then add(id, 0, defID, "IDLE", repeating) end
        end
    end

    for i = #tiles, unique + 1, -1 do tiles[i] = nil end
    if unique > 0 and repaint then
        atlasColumns = math.ceil(math.sqrt(unique))
        gpu.paintAtlas(atlasColumns, tileSize, paintTiles)
    end
    if changed or count ~= batch.count then gpu.upload(batch, count) end
    factoryDirty, atlasDirty, otaIcons = false, false, WG.OtaIcons
end

-- Subscribe to unit events only while the shortcut is held. Defer reads
-- until drawing, after Recoil has committed the new queues.
local function mark(_, id)
    pending[id] = true
end

widget.UnitCreated = mark
widget.UnitFinished = mark
widget.UnitCommand = mark
widget.UnitCmdDone = mark
widget.UnitIdle = mark
widget.UnitTaken = mark
widget.UnitGiven = mark

function widget:UnitDestroyed(id)
    pending[id] = false
end

function widget:SelectionChanged(units)
    if inverted then return end
    for _, id in ipairs(selected) do pending[id] = true end
    for _, id in ipairs(units) do pending[id] = true end
    selected = units
end

local callbacks = {
    "UnitCreated", "UnitFinished", "UnitCommand", "UnitCmdDone", "UnitIdle",
    "UnitTaken", "UnitGiven", "UnitDestroyed", "SelectionChanged",
    "DrawWorld", "DrawScreen",
}

local function setActive(value)
    active = value
    for _, name in ipairs(callbacks) do
        if value then widgetHandler:UpdateCallIn(name) else widgetHandler:RemoveCallIn(name) end
    end
    if not value then
        teams, pending, paths, native, factories = nil, nil, nil, nil, nil
        selected, watch = nil, nil
    end
    rescan = true
end

local function scanTeams()
    teams, pending, paths, native, factories = {}, {}, {}, {}, {}
    selected, watch = Spring.GetSelectedUnits(), {}
    local list = fullView and Spring.GetTeamList() or Spring.GetTeamList(allyTeam)
    for _, team in ipairs(list) do
        if team ~= gaia and not (WG.Fog and WG.Fog.HideOrders(team)) then
            teams[team] = true
            for _, id in ipairs(Spring.GetTeamUnits(team)) do updateUnit(id, team) end
        end
    end
    pathsDirty, factoryDirty, rescan = true, true, false
end

function widget:Update(dt)
    local _, _, meta, shift = Spring.GetModKeyState()
    local show = shift and meta and not Spring.IsGUIHidden()
    if show ~= active then setActive(show) end
    if not show then return end
    local _, full = Spring.GetSpectatingState()
    local ally, invert = Spring.GetMyAllyTeamID(), Spring.GetInvertQueueKey()
    if ally ~= allyTeam or full ~= fullView or invert ~= inverted then
        allyTeam, fullView, inverted = ally, full, invert
        rescan = true
    end
    if rescan then scanTeams() end
    refreshIn = refreshIn - dt
    if refreshIn <= 0 then
        -- Recoil can turn a patrol into a fight or insert an attack without
        -- a player command. Only these queues need a periodic head check.
        for id, path in pairs(watch) do
            if pending[id] == nil then
                local cmd, _, tag = getCommand(id)
                if cmd ~= path[1] or tag ~= path.tag then pending[id] = true end
            end
        end
    end
end

function widget:DrawWorld()
    for id, present in pairs(pending) do
        updateUnit(id, present and Spring.GetUnitTeam(id))
        pending[id] = nil
    end
    if pathsDirty then uploadPaths() end
    if next(native) then Spring.DrawUnitCommands(native, true) end
    gpu.drawLines()
    for i = 1, markerCount * 4, 4 do
        addIcon(markers[i], markers[i+1], markers[i+2], markers[i+3])
    end
end

function widget:DrawScreen()
    if factoryDirty or (refreshIn <= 0 and next(factories)) then
        refreshFactories()
    end
    if refreshIn <= 0 then refreshIn = 0.15 end
    gpu.drawIcons(width, height, pitch, tileSize, atlasColumns)
end

function widget:ViewResize()
    width, height = widgetHandler:GetViewSizes()
    local scale = ui.ScaleFactor()
    pitch, border = floor(42 * scale + 0.5), math.ceil(2 * ui.iconFrame * scale)
    tileSize, fontSize = pitch + border, 16 * scale
    factoryDirty, atlasDirty = true, true
end

function widget:Initialize()
    local ok, err = pcall(gpu.initialize)
    if not ok then
        Spring.Echo("Show Orders GL4 initialization failed", err)
        widgetHandler:RemoveWidget(self)
        return
    end
    self:ViewResize()
    refreshIn = 0
    setActive(false)
end

function widget:Shutdown()
    gpu.shutdown()
end
