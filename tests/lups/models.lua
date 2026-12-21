-- Run from the repository root with lua5.1 tests/lups/models.lua.
local function modelPieces(name)
    local file = assert(io.open("objects3d/" .. name, "rb"))
    local data = file:read("*a")
    file:close()
    local pieces = {}
    if name:lower():match("%.dae$") then
        for piece in data:gmatch([=[<node%s+[^>]-name=["']([^"']+)["']]=]) do
            pieces[piece] = true
        end
        return pieces
    end

    -- S3O stores zero-based offsets into the file as little-endian integers.
    assert(data:sub(1, 11) == "Spring unit", "Unsupported model: " .. name)
    local function uint(offset)
        local a, b, c, d = data:byte(offset + 1, offset + 4)
        return a + 256 * (b + 256 * (c + 256 * d))
    end
    local function visit(offset)
        pieces[assert(data:match("^[^%z]+", uint(offset) + 1))] = true
        local count, children = uint(offset + 4), uint(offset + 8)
        for i = 0, count - 1 do visit(uint(children + 4 * i)) end
    end
    visit(uint(36))
    return pieces
end

UnitDefNames = {}
local files = assert(io.popen([[find units -type f -name '*.lua' | sort]]))
for path in files:lines() do
    for name, def in pairs(dofile(path)) do
        UnitDefNames[name:lower()] = {id = name, model = def.objectname}
    end
end
files:close()

-- Use the widget's real preset merging, regardless of the current month.
widget, Spring = {}, {}
VFS = {Include = function(path) return dofile((path:gsub("^LuaRules/", "luarules/"))) end}
function include(path) return dofile("luaui/" .. path) end
dofile("luaui/widgets/gfx_lups_manager.lua")

for _, config in ipairs({assert(effectUnitDefs), assert(effectUnitDefsXmas)}) do
    for name, effects in pairs(config) do
        local unit = assert(UnitDefNames[name], "Unknown LUPS unit: " .. name)
        local pieces = modelPieces(unit.model)
        for _, effect in ipairs(effects) do
            assert(not effect.priority, name .. " must set priority inside options")
            local level = effect.options.priority or 3
            assert(level >= 1 and level <= 4, name .. " has an invalid LUPS priority")
            local piece = effect.options.piece
            if piece then
                assert(pieces[piece], name .. " is missing " .. piece .. " in " .. unit.model)
            end
        end
    end
end
print("LUPS unit and model references passed")
