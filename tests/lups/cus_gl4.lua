-- Exercise CUS material selection and submission with a simulated GL4 driver.
local function noop() end
local function yes() return true end
local function zero() return "" end
local function unit(faction, normal)
    return {
        model = {textures = {tex1 = "unit.dds", tex2 = "unit2.dds"}},
        customParams = {faction = faction, normaltex = normal},
    }
end

local header = "DDS " .. string.rep("\0", 80) .. "DXT5" .. string.rep("\0", 40)
local block = string.rep("a", 16)
local files = {
    ["flat.dds"] = header .. block:rep(4097),
    ["detail.dds"] = header .. block:rep(4096) .. string.rep("b", 16),
    ["damage.dds"] = header .. block,
    ["damage_wreck.dds"] = true, ["unittextures/unit_wreck.dds"] = true,
    ["unittextures/unit2_wreck.dds"] = true,
}

local shader, draws, masks, reads, programs = nil, {}, {}, {}, {}
local LuaShader = setmetatable({GetEngineUniformBufferDefs = zero, GetQuaternionDefs = zero}, {
    __call = function(_, src, name)
        programs[name] = src.definitions
        return {
            shaderObj = name, Initialize = yes,
            uniforms = {texture1 = {}, normalTex = {}},
            Finalize = function() programs[name] = nil end,
        }
    end,
})
local function newArray()
    local ids = {}
    return {
        AttachVertexBuffer = noop, AttachIndexBuffer = noop, AttachInstanceBuffer = noop,
        AddUnitsToSubmission = function(_, id) ids[#ids+1] = id end,
        RemoveFromSubmission = function(_, i)
            ids[i+1] = ids[#ids]
            ids[#ids] = nil
        end,
        Submit = function()
            assert(#ids > 0 and not draws[shader])
            draws[shader] = table.concat(ids, ",")
        end,
    }
end

local gadget, vfs = {}, {}
local ids, flags, progress, cloaked = {1,2,3,4,5,6}, {1,1,1,1,1,1}, 0.5, false
local env = setmetatable({
    gadget = gadget, gadgetHandler = {IsSyncedCode = function() return false end, AddChatAction = noop},
    Platform = {glHaveGL4 = true}, VFS = vfs,
    UnitDefs = {unit("arm", "flat.dds"), unit("core", "flat.dds"), unit("arm", "detail.dds"),
        unit("arm", "damage.dds"), {}, unit("gok", "flat.dds")},
    FeatureDefs = {}, GG = {GetBrdfTexture = zero, GetEnvTexture = zero},
    math = setmetatable({bit_and = function(flag, mask)
        -- Only opaque or hidden flags are used by this test.
        return mask == 16 and 0 or flag % 2
    end}, {__index = math}),
    GL = {}, gl = {
        GetVBO = function() return {ModelsVBO = noop, Define = noop, InstanceDataFromUnitIDs = noop} end,
        GetVAO = newArray, UseShader = function(s) shader = s end,
        Texture = function(slot) assert(slot == 0 or slot == 2, "Inactive sampler bound") end,
        Culling = function(enabled) assert(enabled == false, "Open surfaces must be double-sided") end,
    },
    Spring = {
        Echo = noop, GetConfigInt = function(_, value) return value end,
        ClearUnitsPreviousDrawFlag = noop, ClearFeaturesPreviousDrawFlag = noop,
        GetRenderUnitsDrawFlagChanged = function() return ids, flags end,
        GetRenderFeaturesDrawFlagChanged = function() return {}, {} end,
        GetUnitDefID = function(id) return id end, GetUnitDrawFlag = function() return 1 end,
        GetUnitIsBeingBuilt = function(id) return id == 6 and progress < 1, id == 6 and progress or 1 end,
        GetUnitIsCloaked = function(id) return id == 2 and cloaked end,
        ValidUnitID = yes, GetUnitIsDead = noop,
        SetUnitEngineDrawMask = function(id, mask) masks[id] = mask end,
    },
}, {__index = _G})
function vfs.Include(path)
    if path:match("LuaShader.lua$") then return LuaShader end
    return setfenv(assert(loadfile(path)), env)()
end
function vfs.FileExists(path) return files[path] ~= nil end
function vfs.LoadFile(path)
    reads[path] = (reads[path] or 0) + 1
    return files[path] or ""
end

vfs.Include("luarules/gadgets/cus_gl4.lua")
gadget:Initialize()
assert(reads["flat.dds"] == 1)
assert(programs.CUS_unit_forward:find("#define CUS_CONSTANT_NORMAL"))
assert(not programs.CUS_unit_detail_forward:find("#define CUS_CONSTANT_NORMAL"))
assert(programs.CUS_unit_health_forward:find("CUS_MATERIAL_OPTIONS 394"))
local function check(expected, deferred)
    draws = {}
    gadget:DrawWorldPreUnit()
    gadget:DrawOpaqueUnitsLua(deferred, false, false)
    local mode = deferred and "deferred" or "forward"
    assert(draws["CUS_unit_" .. mode] == expected)
    assert(draws["CUS_unit_detail_" .. mode] == "3")
    assert(draws["CUS_unit_health_" .. mode] == "4")
    assert(not masks[5], "Units without a model must retain the engine draw mask")
    ids, flags = {}, {}
end
check("1,2")
assert(not masks[6], "Engine draws unfinished units")
progress = 1
gadget:UnitFinished(6)
check("1,2,6", true)
cloaked = true
gadget:UnitCloaked(2)
check("1,6")
assert(masks[2] == 255)
cloaked = false
gadget:UnitDeCloaked(2)
check("1,6,2")
ids, flags = {1,6}, {128,0}
check("2", true)
gadget:Shutdown()
assert(not next(programs) and masks[2] == 255)
print("CUS GL4 materials, shared submissions, visibility and teardown passed")
