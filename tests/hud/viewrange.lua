-- Run with lua5.1 tests/hud/viewrange.lua from the game root.
local function noop() end
local function configure(width, depth, factor, current)
    local range, overlay
    local env = setmetatable({
        Game = {mapSizeX = width * 512, mapSizeZ = depth * 512, squareSize = 8},
        VFS = {Include = noop}, include = noop,
        LUAUI_DIRNAME = "LuaUI/", LUAUI_VERSION = "test",
        gl = {GetViewRange = function() return 4, 8000, 4, current or 32768 end},
        Spring = {
            GetConfigFloat = function(key)
                assert(key == "OverheadMaxHeightFactor")
                return factor
            end,
            SetConfigFloat = function(key, value, temporary)
                assert(key == "OverheadMaxHeightFactor" and temporary == true)
                overlay = value
            end,
            SendCommands = function(command)
                if type(command) == "string" then
                    range = assert(tonumber(command:match("^maxviewrange (%d+)$")))
                end
            end,
        },
    }, {__index = _G})
    setfenv(assert(loadfile("luaui/main.lua")), env)()
    return range, overlay
end

local range, overlay = configure(16, 16, 1.5)
assert(not range and not overlay, "Small maps should keep the engine defaults")
range, overlay = configure(40, 40, 1.5)
assert(range >= 36480 + math.sqrt(2) * 20480 and range <= 65536 and not overlay)
assert(not configure(40, 40, 1.5, 65536), "Never reduce a higher view range")
range, overlay = configure(60, 60, 1.5)
assert(range == 65536 and overlay > 1 and overlay < 1.5)
range, overlay = configure(60, 60, 1)
assert(range == 65536 and not overlay, "Respect lower zoom settings")
local wide = configure(32, 12, 1)
assert(wide == configure(12, 32, 1) and wide >= (1.333 + 1) * 32 * 512)
print("View range tests passed")
