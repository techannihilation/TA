-- Only empty cells may receive additional start metal. Keep the actual grid
-- untouched during deployment so it never contains tentative starting points.
local width, height = Spring.GetMetalMapSize()
local size = Game.metalMapSquareSize
local floor, min, max = math.floor, math.min, math.max

local function readScale()
    if VFS.FileExists("mapinfo.lua", VFS.MAP) then
        local ok, info = pcall(function() return VFS.Include("mapinfo.lua", nil, VFS.MAP) end)
        if ok and type(info) == "table" then
            return max(0, tonumber(info.maxmetal or info.maxMetal) or 0.02)
        end
    else
        local smd = VFS.DirList("maps/", "*.smd", VFS.MAP)[1]
        if smd then
            local data = VFS.LoadFile(smd, VFS.MAP):lower():gsub("//[^\n]*", "")
            return max(0, tonumber(data:match("maxmetal%s*=%s*([^;%s]+)")) or 0.02)
        end
    end
    return 0.02 -- Recoil's MapInfo default
end

local scale = readScale()

local function read(cell)
    return Spring.GetMetalAmount(cell % width, floor(cell / width))
end

local function write(cell, amount)
    Spring.SetMetalAmount(cell % width, floor(cell / width), amount)
    return read(cell)
end

-- Original Techno Lands pads use four cells and truncate each cell to a
-- multiple of maxMetal. Legacy layouts belong to the map and are read only.
local function original(spot, m, place, preview)
    local x = floor(spot.x / size - 0.5)
    local z = floor(spot.z / size - 0.5)
    spot.cells = {}
    if scale <= 0 or x < 0 or z < 0 or x + 1 >= width or z + 1 >= height then return end
    local amount = min(255, floor(255 * m / scale)) * scale
    local cell = z * width + x
    for _, index in ipairs({cell, cell + 1, cell + width, cell + width + 1}) do
        local value = read(index)
        if value == 0 then
            if place then value = write(index, amount)
            elseif preview then value = amount end
        end
        if value > 0 then spot.cells[index] = value end
    end
end

-- A T1 extractor requests 0.001 from every cell strictly inside its radius.
-- Choose the smallest compact patch that fits the requested income, keeping
-- the usual 2x2 pad when possible. A low maxMetal may require more cells.
local function makePatch(income)
    local radius = Game.extractorRadius
    if scale <= 0 or radius <= 0 or income <= 0 then return end
    local units = max(1, floor(income * 1000 / scale + 0.5))
    local count = min(units, max(4, math.ceil(units / 255)))
    local side = min(math.ceil(radius / size), max(width, height))
    local offsets = {}
    for z = -side, side - 1 do
        for x = -side, side - 1 do
            local d = ((x + 0.5)^2 + (z + 0.5)^2) * size^2
            if d < radius^2 then
                offsets[#offsets + 1] = {x = x, z = z, distance = d}
            end
        end
    end
    table.sort(offsets, function(a, b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        if a.z ~= b.z then return a.z < b.z end
        return a.x < b.x
    end)
    count = min(count, #offsets)
    if count == 0 then return end
    return {offsets = offsets, units = units, count = count}
end

-- Fill the nearest free cells first. A continuous metal map can have a few
-- gaps, or none at all. Never replace or claim existing metal as a new spot.
local function plan(patch, x, z, reserved)
    local indices = {}
    for _, offset in ipairs(patch.offsets) do
        local cx, cz = x / size + offset.x, z / size + offset.z
        if cx >= 0 and cz >= 0 and cx < width and cz < height then
            local index = cz * width + cx
            if not reserved[index] and read(index) == 0 then
                indices[#indices + 1] = index
                if #indices == patch.count then break end
            end
        end
    end
    local count = #indices
    if count == 0 then return end
    local cells, units = {}, min(patch.units, count * 255)
    for i, index in ipairs(indices) do
        cells[index] = (floor(units / count) + (i <= units % count and 1 or 0)) * scale
    end
    return cells, count
end

local function commit(spot)
    local ordered = {}
    for cell in pairs(spot.cells) do ordered[#ordered + 1] = cell end
    table.sort(ordered)
    for _, cell in ipairs(ordered) do
        -- Write in the middle of the target quantization bin so converting to
        -- float on non-integer scales does not drop a byte from the result.
        local amount = min(255 * scale, spot.cells[cell] + scale * 0.5)
        spot.cells[cell] = write(cell, amount)
    end
    -- LuaRules reloads cannot identify our cells from their amounts alone.
    Spring.SetTeamRulesParam(spot.teamID, spot.key, spot.x .. ":" .. spot.z .. ":" .. table.concat(ordered, ","))
end

local function restore(spot)
    local saved = Spring.GetTeamRulesParam(spot.teamID, spot.key)
    if not saved then return false end
    local x, z, indices = saved:match("^(%d+):(%d+):(.+)$")
    spot.x, spot.z, spot.cells = tonumber(x), tonumber(z), {}
    for cell in indices:gmatch("%d+") do
        spot.cells[tonumber(cell)] = read(tonumber(cell))
    end
    return true
end

return {scale = scale, original = original, makePatch = makePatch, plan = plan, commit = commit, restore = restore}
