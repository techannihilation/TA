-- Run with lua5.1 tests/lups/instancebatch.lua from the game root.
-- Exercise the real submission paths without a GL context.
local objects, draws, uploads, rows, models = 0, 0, 0, 0, 0
local flag, lastCount, lastOffset, lastData = 1
local function noop() end
local function allocate(target)
    objects = objects + 1
    return {
        Define = function(self, capacity, layout)
            self.capacity, self.stride = capacity, 0
            for _, attr in ipairs(layout or {}) do self.stride = self.stride + (attr.size or 4) end
        end,
        Upload = function(self, data, _, offset, first, last)
            if not offset then return end
            assert(first == 1 and last <= #data and last % self.stride == 0)
            assert(offset + last / self.stride <= self.capacity)
            uploads = uploads + 1
            if target == "history" then
                rows, lastOffset = rows + 1, offset
            end
            lastData = data
        end,
        InstanceDataFromUnitIDs = function(self, ids, attribute)
            assert(attribute == 5 and #ids <= self.capacity)
            models = #ids
        end,
        AttachVertexBuffer = noop, AttachIndexBuffer = noop, AttachInstanceBuffer = noop,
        BindBufferRange = noop, UnbindBufferRange = noop,
        DrawElements = function(_, _, indices, offset, instances)
            assert(offset == 0 and instances > 0 and indices % 3 == 0)
            draws, lastCount = draws + 1, instances
        end,
        Delete = function(self)
            assert(not self.deleted)
            self.deleted, objects = true, objects - 1
        end,
    }
end
local live = true
local env = setmetatable({
    GL = {SHADER_STORAGE_BUFFER = "history"}, widget = {}, thisGameFrame = 0,
    Game = {squareSize = 8, mapSizeX = 2048, mapSizeZ = 2048},
    UnitDefs = {}, WeaponDefs = {}, VFS = {},
    gl = setmetatable({
        GetVBO = allocate, GetVAO = allocate,
        CreateShader = function() return 1 end,
        GetEngineUniformBufferDef = function() return "" end,
        GetUniformLocation = function(_, name) return name end,
    }, {__index = function() return noop end}),
    Spring = {
        GetGameFrame = function() return 0 end,
        GetUnitDrawFlag = function() return flag end,
        GetProjectilePosition = function(id) return id, 100, 200 end,
        GetProjectileVelocity = function() return 0, 10, 0 end,
        GetProjectileDefID = function() return live and 1 end,
        IsSphereInView = function() return true end,
    },
}, {__index = _G})
local function load(path)
    if path == "LuaUI/Widgets/Include/LuaShader.lua" then
        return {GetQuaternionDefs = function() return "" end}
    end
    return setfenv(assert(loadfile(path)), env)()
end
env.VFS.Include = load
load("lups/headers/general.lua")
load("lups/headers/vectors.lua")

local flash = load("lups/particleclasses/groundflash.lua")
flash.Initialize()
local group = {visible = true}
for i = 1, 25 do
    group[i] = flash.Create({pos = {0,0,0}, size = 80, life = 20})
    group[i].visible = true
end
flash.DrawLayer({[-1] = group}, -32)
assert(draws == 1 and lastCount == 25 and lastData[1] == 0 and lastData[3] == 10)
local before = uploads
flash.DrawLayer({[-1] = group}, -32)
assert(draws == 2 and uploads == before)
group = {flash.Create({pos = {1024,0,1024}, size = 512, life = 10}), visible = true}
group[1].visible = true
flash.DrawLayer({[-1] = group}, -32)
assert(lastCount == 4 and lastData[39] == 64 and lastData[40] == 64)
flash.Finalize()
assert(objects == 0)

local trail = load("lups/particleclasses/ribbons.lua")
trail.Initialize()
group = {visible = true}
local function add(id)
    local fx = trail.Create({projectile = id, size = 3, decayRate = 1})
    fx.visible = true
    group[id] = fx
    group.dirty = true
end
local function render() trail.DrawLayer({[-1] = group}, 1) end
add(1)
add(2)
render()
assert(rows == 3 and lastCount == 2 and lastOffset == 16)
render()
assert(rows == 3, "Duplicate history upload between simulation frames")
for n = 1, 4 do
    env.thisGameFrame = n
    for _, fx in ipairs(group) do fx:Update(1) end
    render()
    assert(rows == 3+n and lastOffset == n%3*16)
end
for i = 3, 20 do add(i) end
render()
assert(rows == 10 and lastCount == 20)
group[1].visible, group.dirty = false, true
render()
assert(rows == 13 and lastCount == 19 and lastData[1] == 2)
live = false
group[2]:Update(5)
assert(not group[2]:Visible() and not group[2]:Valid())
trail.Finalize()
assert(objects == 0)

local simple = load("lups/particleclasses/simpleparticles2.lua")
simple.Initialize()
local particles = {}
for i = 1, 10 do
    local fx = simple.Create({unit = i, life = 40, count = 3, texture = "flare"})
    fx.visible = true
    particles[i] = {fx, visible = true}
end
local function submit() return simple.DrawBatch(particles, "", 0) end
before = draws
assert(not next(submit()) and draws == before+1 and lastCount == 30 and models == 30)
before = uploads
env.thisGameFrame = 5
submit()
assert(uploads == before, "Animation must not re-upload particle attributes")
particles[1][1]:ReInitialize()
submit()
assert(uploads == before+1)
flag = 128
assert(submit()[1], "Iconified units must not use a stale transform")
flag = 1
particles[10] = nil
simple.batchDirty = true
assert(not next(submit()) and models == 27 and lastCount == 27)
simple.Finalize()
assert(objects == 0)
print("GroundFlash tiling, Ribbon ring buffer and particle instances passed")
