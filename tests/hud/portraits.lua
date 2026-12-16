-- Run with lua5.1 tests/hud/portraits.lua from the game root.
local unitDefs, sizes = {}, {}
for id, size in ipairs({102, 108, 140, 256}) do
    unitDefs[id] = {name = "unit" .. id}
    sizes["LuaUI/Images/oldunitpics/unit" .. id .. ".png"] = size
end
unitDefs[5] = {name = "missing"}

local queries, bound, uv = 0
local env = {
    WG = {}, UnitDefs = unitDefs,
    VFS = {FileExists = function(file) return sizes[file] ~= nil end},
    gl = {
        TextureInfo = function(file)
            queries = queries + 1
            return {xsize = sizes[file], ysize = sizes[file]}
        end,
        Texture = function(file) bound = file return true end,
        TexRect = function(x, y, right, top, ...)
            assert(bound and x == 10 and y == 20 and right == 110 and top == 120)
            uv = {...}
        end,
    },
}
local ui = setfenv(assert(loadfile("luaui/widgets/Include/Classic.lua")), env)()
local function paint(id)
    local file = ui.Icon(id)
    ui.IconRect(file, 10, 20, 110, 120)
    assert(bound == false, "texture leaked after portrait")
    return file
end
assert(ui.iconFrame == 0.30)
assert(paint(1) == "#1" and queries == 0 and #uv == 0)
env.WG.OtaIcons = true
for id, border in ipairs({3, 6, 6}) do
    local file = paint(id)
    local inset = 0.70 * border / sizes[file]
    assert(math.abs(uv[1] - inset) < 1e-8)
    assert(uv[2] == 1 - uv[1] and uv[3] == uv[2] and uv[4] == uv[1], "flipped portrait")
    paint(id)
    assert(queries == id, "texture dimensions queried more than once")
end
assert(sizes[paint(4)] == 256 and #uv == 0, "unframed artwork was cropped")
assert(paint(5) == "#5" and #uv == 0, "missing original must fall back to Techa")
env.WG.OtaIcons = false
assert(paint(1) == "#1" and #uv == 0, "OTA coordinates leaked into modern artwork")
print("Portrait frame and fallback checks passed")
