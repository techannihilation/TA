-- Lua 5.1 regression test for the actual deferred light instance submission.
local function noop() end
local uploads, draws, objects, shaders = {}, {}, 0, 0
local function newObject()
    objects = objects + 1
    return {
        Define = function(self, capacity, layout)
            self.capacity, self.stride = capacity, #layout == 2 and 8 or 11
        end,
        Upload = function(self, data, attr, offset, first, last)
            assert(attr == -1 and offset == 0 and first == 1)
            assert(last <= #data and last % self.stride == 0)
            self.count = last / self.stride
            assert(self.count <= self.capacity)
            uploads[#uploads + 1] = {last = last, data = data}
        end,
        AttachInstanceBuffer = function(self, vbo) self.instances = vbo end,
        DrawArrays = function(self, primitive, vertices, first, count)
            assert(primitive == 5 and vertices == 4 and first == 0)
            assert(count > 0 and count == self.instances.count)
            draws[#draws + 1] = count
        end,
        Delete = function(self)
            assert(not self.deleted)
            self.deleted, objects = true, objects - 1
        end,
    }
end

local function read(path)
    local file = assert(io.open(path:gsub("^LuaUI/Widgets", "luaui/widgets"), "rb"))
    local source = file:read("*a")
    file:close()
    return source
end

local gl = {
    GetVAO = newObject, GetVBO = newObject, GetEngineUniformBufferDef = function() return "" end,
    UseShader = noop, Texture = noop, Blending = noop, GetShaderLog = function() return "compile failed" end,
    CreateShader = function(source)
        assert(source.vertex:find("gl_VertexID") and source.fragment:find("fragColor"))
        shaders = shaders + 1
        return shaders
    end,
    DeleteShader = function(shader) assert(shader) shaders = shaders - 1 end,
}
local wg, widget, removed = {}, {}, false
local env = setmetatable({
    WG = wg, widget = widget, widgetHandler = {RemoveWidget = function() removed = true widget:Shutdown() end},
    gl = gl, GL = {TRIANGLE_STRIP = 5}, VFS = {LoadFile = read},
    Platform = {glSupportClipSpaceControl = true},
    Spring = {GetConfigInt = function() return 1 end, Echo = noop},
}, {__index = _G})
setfenv(assert(loadfile("luaui/widgets/gfx_deferred_rendering.lua")), env)()
widget:Initialize()
assert(not removed and shaders == 3 and wg.DeferredLighting_RegisterFunction)
local function render()
    widget:Update()
    widget:DrawWorld()
    widget:DrawScreenEffects()
end
render()
assert(not wg.deferredLightsActive and #uploads == 0 and #draws == 0)

local sample = {px = 11, py = 12, pz = 13, dx = 2, dy = 4, dz = 6, colMult = 0.5,
    param = {r = 1, g = 2, b = 3, radius = 150, glowradius = 120, type = "Cannon"}}
local nb, np, stable = 1, 2, false
wg.lighteffects = {collect = function(beams, _, points)
    for i = 1, nb do beams[i] = sample end
    for i = 1, np do points[i] = sample end
    return beams, nb, points, np, stable
end}
render()
assert(wg.deferredLightsActive and objects == 4 and #uploads == 2)
assert(uploads[1].last == 16 and uploads[1].data[8] == 120)
assert(uploads[2].last == 11 and uploads[2].data[11] == 6 and uploads[2].data[5] == 0.5)
assert(table.concat(draws, ",") == "2,1,2")
stable = true
render()
assert(#uploads == 2 and #draws == 6)

local function extra(beams, b, points, p) return beams, b, points, p end
wg.DeferredLighting_RegisterFunction(extra)
render()
wg.DeferredLighting_UnregisterFunction(extra)
render()
assert(#uploads == 6)

nb, np, stable = 512, 1536, false
render()
assert(objects == 4 and uploads[7].last == 1536 * 8 and uploads[8].last == 512 * 11)
nb, np, draws = 0, 1, {}
sample.param.type = "MissileLauncher"
render()
assert(#draws == 1 and uploads[9].last == 8 and uploads[9].data[8] == 0)
wg.lighteffects = nil
render()
assert(not wg.deferredLightsActive and #draws == 1)
widget:Shutdown()
assert(objects == 0 and shaders == 0 and not wg.DeferredLighting_RegisterFunction)

-- A failed second shader must release the first and leave no callbacks.
local compile = gl.CreateShader
gl.CreateShader = function(source)
    if shaders == 0 then return compile(source) end
end
widget:Initialize()
assert(removed and shaders == 0 and not wg.DeferredLighting_RegisterFunction)
print("Deferred light batches, growth, reuse and cleanup passed")
