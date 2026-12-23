-- Run the real AirJet submission path with instrumented Recoil buffers.
local frame, uploads, draws, objects, shaders = 0, 0, 0, 0, 0
local flag, count, indexCount = {}, 0, 0
local function noop() end
local function buffer()
    objects = objects + 1
    return {
        Define = function(self, capacity) self.capacity = capacity end,
        Upload = function(self, values)
            if self.capacity == 8 then
                -- First quad of two, mirrored Z direction, three hidden ancestors.
                assert(#values == 8 * 19 and values[1] == -40 and values[2] == -5)
                assert(values[11] == 1 and values[16] == 3 and values[19] == 0)
            end
        end,
        InstanceDataFromUnitIDs = function(self, ids, attribute)
            assert(attribute == 5 and #ids <= self.capacity)
            uploads = uploads + 1
        end,
        AttachVertexBuffer = noop, AttachIndexBuffer = noop, AttachInstanceBuffer = noop,
        DrawElements = function(_, _, indices, offset, instances)
            assert(offset == 0 and instances > 0)
            draws, count, indexCount = draws + 1, instances, indices
        end,
        Delete = function(self)
            assert(not self.deleted)
            self.deleted, objects = true, objects - 1
        end,
    }
end
local gl = setmetatable({
    GetVBO = buffer, GetVAO = buffer,
    CreateShader = function() shaders = shaders + 1 return shaders end,
    DeleteShader = function() shaders = shaders - 1 end,
    GetEngineUniformBufferDef = function() return "" end,
}, {__index = function() return noop end})
local env = setmetatable({
    gl = gl, GL = {},
    VFS = {Include = function() return {GetQuaternionDefs = function() return "" end} end},
    Spring = {
        Echo = noop, GetGameSeconds = function() return 0 end,
        GetUnitPieceMap = function() return {1, 2, 3, 4} end,
        GetUnitPieceInfo = function(_, piece) return {parent = piece - 1} end,
        GetDrawFrame = function() return frame end,
        GetUnitDrawFlag = function(id) return flag[id] or 1 end,
    },
}, {__index = _G})
local build = setfenv(assert(loadfile("lups/headers/airjetbatch.lua")), env)()
local jet = setfenv(assert(loadfile("lups/particleclasses/airjet.lua")), env)()
local left, right = {}, {}
local geometry = {[left] = true, [right] = true}
local draw, release = build(jet, geometry, "", "")
local function emitter(def)
    return setmetatable({definition = def, piecenum = 4, width = 5, length = 40}, {__index = jet.Default})
end
local function unit()
    return {emitter(left), emitter(right), visible = true, batchState = {visible = true}}
end
local groups = {[10] = unit(), [11] = unit()}
local function render()
    frame = frame + 1
    return draw(groups, "", 4)
end
assert(not next(render()))
assert(uploads == 1 and draws == 1 and count == 2 and indexCount == 12)
draw(groups, "Distortion", 4)
render()
assert(uploads == 1 and draws == 3, "Stable groups should reuse the same instance buffer")

-- Model matrices can be stale for offscreen and iconified aircraft.
flag[11] = 0
assert(render()[11] and count == 1 and uploads == 2)
flag[11] = 128
assert(render()[11] and uploads == 2)
flag[10] = 0
local before = draws
assert(render()[10] and draws == before and objects == 4)
flag[10], flag[11] = 1, 1
assert(not next(render()) and count == 2)
local previous = uploads
groups[11] = unit()
assert(not next(render()) and uploads == previous + 1, "Recycled unit IDs need fresh offsets")

-- Growing the fleet must replace the VAO and instance buffer without leaks.
for id = 12, 49 do groups[id] = unit() end
render()
assert(count == 40 and objects == 4)
groups[10].batchState = nil
jet.batchDirty = true
assert(render()[10] and count == 39)
groups, jet.batchDirty = {[10] = unit()}, true
groups[10][2] = nil
render()
assert(count == 1 and indexCount == 6 and objects == 4)
geometry[left], groups, jet.batchDirty = nil, {}, true
render()
assert(objects == 0)
release()
assert(shaders == 0)

-- ThundAirJet shares the mesh and only copies the scene for refraction.
setfenv(assert(loadfile("lups/headers/general.lua")), env)()
local thund = setfenv(assert(loadfile("lups/particleclasses/thundairjet.lua")), env)()
local high, copies, textures = false, 0, 0
env.widget = {}
env.Spring.GetGameFrame = function() return frame end
env.Spring.GetUnitRadius = function() return 20 end
env.Spring.IsUnitVisible = function(_, radius) return radius == 60 end
env.LupsDistortionsEnabled = function() return high end
env.VFS.Include = function(path)
    if path == "lups/headers/airjetbatch.lua" then return build end
    return {GetQuaternionDefs = function() return "" end}
end
gl.CreateTexture = function() textures = textures + 1 return textures end
gl.DeleteTexture = function() textures = textures - 1 end
gl.CopyToTexture = function() copies = copies + 1 end
thund.Initialize()
local opts = {piecenum = 4, noIconDraw = true, priority = 3, length = 40, width = 5, emitVector = {0,0,1}}
local jets = {}
for id = 1, 24 do
    local group = {thund.Create(opts)}
    group.visible = thund:GroupVisibility(id, group, false, 3, noop)
    jets[id] = group
end
assert(not next(thund.DrawBatch(jets, "", 32)))
assert(copies == 0 and textures == 0 and count == 24)
high, frame = true, frame + 1
thund.DrawBatch(jets, "", 32)
assert(copies == 1 and textures == 1 and count == 24)
thund.ReleaseDistortionTargets()
assert(textures == 0)
for id, group in pairs(jets) do
    group.visible = thund:GroupVisibility(id, group, true, 4, noop)
    assert(not group.visible and not group[1].visible)
    group[1]:Destroy()
end
thund.DrawBatch(jets, "", 32)
assert(copies == 1 and objects == 0)
thund.Finalize()
assert(shaders == 0)

-- Software renderers may expose a VAO function but refuse the allocation.
gl.GetVAO = noop
draw, release = build(jet, geometry, "", "")
groups, jet.DrawBatch = {[10] = unit()}, draw
assert(render() == groups and not jet.DrawBatch)
assert(objects == 0 and shaders == 0)
release()
assert(objects == 0 and shaders == 0)
print("AirJet instancing, reuse, visibility and fallback passed")
