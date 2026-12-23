-- Run with lua5.1 tests/shields/run.lua from the game root.
local frame, strength, count, uploads = 0, nil, nil, 0
local enabled, multiple, quality, cameraHeight = true, false, 1, 400
local calls, mode, cull, lastUpload = {}, nil, nil, nil
local function noop() end
local function identity(v) return v end
local function newBuffer(target, dynamic)
    local capacity
    return {
        Define = function(_, n, layout)
            capacity = n
            if target == "indices" then
                assert(layout == "uint")
            else
                assert(#layout == (dynamic and 6 or 1))
            end
        end,
        Upload = function(_, data, attr, offset, first, last)
            if target == "indices" then
                assert(capacity == 20 * 7 * 7 * 3 and #data == capacity)
                for _, index in ipairs(data) do assert(index >= 0 and index < 720) end
                return
            elseif not dynamic then
                -- Each face shares (steps + 1) * (steps + 2) / 2 vertices.
                assert(capacity == 20 * 8 * 9 / 2 and #data == capacity * 4)
                return
            end
            assert(attr == -1 and offset == 0 and first == 1)
            assert(last % 24 == 0 and last <= capacity * 24)
            for i = 1, last do assert(type(data[i]) == "number") end
            lastUpload = {unpack(data, 1, last)}
            count = 0
            for i = 12, 24, 4 do
                if data[i] < 0 then break end
                count = count + 1
            end
            uploads = uploads + 1
        end,
        Delete = noop,
    }
end

local function newArray()
    return {
        AttachVertexBuffer = noop, AttachIndexBuffer = noop, AttachInstanceBuffer = noop, Delete = noop,
        DrawElements = function(_, primitive, n, first, instances, vertex, base)
            assert(primitive == "triangles" and n == 2940 and first == 0 and instances > 0)
            calls[#calls+1] = {cull, instances, base or 0}
        end,
    }
end

local env = setmetatable({
    GG = {Lups = {GetQuality = function() return quality end}},
    gadget = {}, gadgetHandler = {IsSyncedCode = function() return true end},
    SendToUnsynced = function(_, _, _, _, _, _, value) strength = value end,
    Spring = {
        GetGameFrame = function() return frame end,
        GetFrameTimeOffset = function() return 0 end,
        GetCameraPosition = function() return 0, cameraHeight, 0 end,
        GetGroundExtremes = function() return -5, 400, -5, 400 end,
        GetUnitShieldState = function() return enabled, 2500 end,
        IsUnitSelected = function() error("Shield rendering must ignore selection") end,
        GetProjectileDamages = function(id, armor) assert(armor == 0) return id end,
        GetUnitWeaponDamages = function(id, slot, armor)
            assert(id == 13 and slot == 2 and armor == 0)
            return 100
        end,
    },
    Game = {mapSizeX = 4096, mapSizeZ = 4096},
    GL = {COLOR_BUFFER_BIT = 1, DEPTH_BUFFER_BIT = 2, POLYGON_BIT = 4,
        ELEMENT_ARRAY_BUFFER = "indices", UNSIGNED_INT = "uint", TRIANGLES = "triangles", BACK = "back", FRONT = "front"},
    gl = setmetatable({
        CreateShader = identity, GetVBO = newBuffer, GetVAO = newArray,
        CreateFBO = identity, CreateTexture = identity, CreateRBO = identity, IsValidFBO = identity,
        GetMatrixData = function(name)
            assert(name == "viewprojection")
            return 1/4096,0,0,0, 0,1/4096,0,0, 0,0,1,0, 0,0,0,1
        end,
        GetNumber = function()
            assert(multiple, "A single shield should not need an overlap buffer")
            return 0, 0, 1920, 1012
        end,
        GetUniformLocation = function(_, name) return name end,
        Culling = function(side) cull = side end,
        UniformInt = function(name, value)
            assert(name == "surfaceMode")
            mode = value
        end,
    }, {__index = function() return noop end}),
}, {__index = _G})

setfenv(assert(loadfile("luarules/gadgets/lups_shield.lua")), env)()
local function contact(id, x)
    strength = nil
    assert(env.gadget:ShieldPreDamaged(id, 1, 1, 2, true, 2, 13, 0, 0, 0, x, 0, 0) == false)
    return strength
end
assert(contact(10, 0) == nil)
assert(contact(10, 1) == 0.3 and contact(1000, 1) == 1)
assert(contact(-1, 1) == 0.5)

local dome = setfenv(assert(loadfile("lups/particleclasses/shielddome.lua")), env)()
dome.Initialize()
local fx = dome.Create({unit = 2, x = 0, y = 0, z = 0, size = 250,
    shieldCapacity = 2500, colormap1 = {{0,1,0}, {1,0,0}}})
local function draw(t, expected)
    frame, count, uploads, calls = t, nil, 0, {}
    dome.BeginDraw()
    fx:Draw()
    dome.EndDraw()
    assert(count == expected and uploads == 1 and #lastUpload == 24)
    assert(#calls == 1 and calls[1][1] == "back" and calls[1][2] == 1 and mode == 0)
end
enabled = false
dome.BeginDraw()
fx:Draw()
dome.EndDraw()
assert(count == nil, "Disabled shields should be invisible")
enabled = true
draw(1, 0) -- Shield charge is cached for one simulation frame.
fx:AddImpact(1, 250, 0, 0, 1)
fx:AddImpact(2, 250, 1, 0, 1)
draw(2, 1) -- Consecutive repulsion ticks share one wave.
assert(lastUpload[9] == 1 and lastUpload[10] == 0 and lastUpload[11] == 0)
assert(math.abs(lastUpload[12] - 1/15) < 1e-6)
fx:AddImpact(3, -250, 0, 0, 1)
fx:AddImpact(4, 0, 250, 0, 1)
fx:AddImpact(5, 0, 0, 250, 1)
draw(5, 4)
draw(16, 3)
draw(20, 0)

local slots = {unpack(fx.hits)}
for t = 21, 320 do
    for i = 1, 40 do
        fx:AddImpact(t, 250 * math.cos(i), 0, 250 * math.sin(i), 1)
    end
    draw(t, 4)
end
assert(#fx.hits == 4)
for i = 1, 4 do assert(fx.hits[i] == slots[i]) end
draw(335, 0)
-- The camera is inside one dome and outside the rest. Reuse an instance
-- slot with four hits for a different unit without carrying its waves over.
multiple = true
local group = {visible = true}
for i = 1, 40 do
    group[i] = dome.Create({unit = i, x = i * 100, y = 0, z = 0, size = 250,
        shieldCapacity = 5000, colormap1 = {{0,1,0}, {1,0,0}}, visible = true})
end
group[1].y, group[40].visible = cameraHeight, false
group[2]:AddImpact(frame, 200, 200, 0, 0.5)
local function batch()
    uploads, calls = 0, {}
    local remaining = dome.DrawBatch({[-1] = group})
    assert(next(remaining) == nil and uploads == 1)
    assert(#lastUpload == 39 * 24)
end
batch()
assert(mode == 1 and #calls == 2)
assert(calls[1][1] == "back" and calls[1][2] == 38)
assert(calls[2][1] == "front" and calls[2][2] == 1 and calls[2][3] == 38)
assert(lastUpload[1] == 200 and lastUpload[38 * 24 + 1] == 100)
assert(lastUpload[5] == 0.5 and lastUpload[6] == 0.5 and lastUpload[7] == 0)
assert(count == 1 and lastUpload[10] == 0.5 and lastUpload[24+12] == -1)
cameraHeight = 6000
batch()
assert(mode == 2 and #calls == 1 and calls[1][2] == 39 and count == 0)
quality = 3
batch()
assert(mode == 1)
dome.ViewResize()
dome.Finalize()
print("Shield impact and instancing tests passed")
