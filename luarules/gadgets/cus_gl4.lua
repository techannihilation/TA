function gadget:GetInfo()
	return {
		name    = "CUS GL4",
		desc    = "Custom unit shaders, Faction Construction FX and EnergyGlow",
		version = "0.5",
		author  = "ivand, Beherith",
		date    = "20220310",
		license = "Private while in testing mode",
		layer   = 0,
		enabled = true,
	}
end

if gadgetHandler:IsSyncedCode() or not Platform.glHaveGL4 then
	return false
end

-- Beheriths notes

-- Bins / separate VAO and IBO :
-- Flags (drawpass):
-- forward opaque + reflections
-- deferred opaque, all units
-- shadows. Now all units need their vertex displacement for efficient shadows, so better to bind a separate shader for this
-- Shaders / shader configuration via material options:
-- Features
-- simplefeatures: metallic nonwrecks
-- treepbr: Real Trees with proper tex2
-- tree: Shitty Trees
-- wrecks: BAR wrecks
-- Units
-- tanks : -- these are units actually
-- barunits :
-- raptors
-- scavengers
--

-- Cloakedunits for alpha


-- Textures:
-- arm/cor
-- 10x raptorsets
-- 5x featuresets
-- scavengers?
-- Objects (the VAO)
-- 8x 8x 16x -> 8192 different VAOs? damn thats horrible
-- Note that Units and Features cant share a VAO!

-- Can we assume that all BAR units wont have transparency?
-- if yes then we can say that forward and deferred can share!
-- https://stackoverflow.com/questions/8923174/opengl-vao-best-practices
-- Some shader optimization info: https://community.khronos.org/t/profiling-optimizing-a-fragment-shader-in-linux/105144/3



-- TODO:
-- DONE treadoffset unitUniform
-- DONE: BITOPTIONS UNIFOOOOORM!
-- normalmapping
-- raptors
-- tanktracks
-- Reflection camera
-- refraction camera
-- texture LOD bias of -0.5, maybe adaptive for others
-- still extremely perf heavy
-- 1440p, Red Comet, fullscreen zoomed onto a corvp, SSAO on, Bloom On
-- 110 FPS on corvp with oldcus
-- 180 FPS without disablecus
-- 1440p, Red Comet, fullscreen zoomed onto a corvp, SSAO off, Bloom off
-- 130 fps oldcus
-- 256 fps disablecus

-- separate VAO and IBO for each 'bin' for less heavy updates
-- Do alpha units also get drawn into deferred pass? Seems like no, because only flag == 1 is draw into that
-- DONE: dynamically size IBOS instead of using the max of 8192!
-- Starts from 32
-- DONE  new engine callins needed:
-- get the number of drawflaggable units (this is kind of gettable already from the API anyway)
-- get the number of changed drawFlags
-- if the number of changed drawflags > log(numdrawflags) then do a full rebuild instead of push-popping
-- e.g if there are 100 units of a bin in view, then a change of ~ 8 units will trigger a full rebuild?
-- cant know ahead of time how many per-bin changes this will trigger though

-- DONE: write an engine callin that, instead of the full list of unitdrawflags, only returns the list of units whos drawflags have changed!
-- reset this 'hashmap' when reading it
-- also a problem is handling units that died, what 'drawflag' should they get?
-- probably 0

-- TODO: handle fast rebuilds of the IBO's when large-magnitude changes happen
-- this is made difficult by the negative featureID crap


-- TODO: faster bitops maybe?
-- DONE: we dont handle shaderOptions yet for batches, where we are to keep the same shader, but only change its relevant options uniform

-- NOTE: It seems that we are generally, and heavily fragment shader limited in most synthetic tests with large numbers of units spreading into full view
-- in this case, the perf of oldcus and gl4cus is actually similar, (similar FS), but vanilla still outperforms

-- DONE: Too many varyings are passed from VS to FS.
-- Specify some as flat, to avoid interpolation (e.g. teamcolor and selfillummod and maybe even fogfactor
-- reduce total number of these varyings
-- we can save a varying here and there, but mostly done

-- Done: GetTextures() is not the best implementation at the moment

-- NOTE: in general, a function call is about 10x faster than a table lookup....

-- DONE: fully blank normal map for non-normal mapped units (or else risk having to write a shader for that bin, which wont even get used

-- DONE: alpha cloaked unitses :/
-- also handled by completely leaving them out

-- Done: feature drawing bits too

-- TODO: rewrite treewave

-- DONE: feature override metalness/roughness via uniforms

-- TODO: fix flashlights to be piece-unique

-- DONE: AVOID DISCARD in FS AT ALL COST!
-- 500 armcom fullview is 82 vs 108 fps with nodiscard!
-- Even if discard is in a never-called dynamically uniform!
-- only transparent features need discard

-- DONE:
-- only ever use discard in deferred pass, dont use it in forward refl or shadow though
-- DEFERRED FEATURE TREE DRAW IS WRONG

-- TODO: investigate why/how refraction pass doesnt ever seem to get called
-- kill the entire pass with fire (by ignoring its existence)

-- TODO: reduce the amount of deferred buffers being used from 6 to 4

-- DONE: add a wreck texture to raptors! It uses lavadistortion texture, its fine

-- TODO: Use a 3d texture lookup instead of perlin implementation for damage shading

-- TODO: separate out damaged units for better perf, damage shading is not free! (as damage is not dynamically uniform across all shader invocations)
-- very difficult, unsure if worth anything in the long run

-- TODO: Also add alpha units to deferred pass somehow?

-- TODO: engine side: optimize shadow camera as it massively overdraws

-- Done: reflection camera is also totally fucked up
-- It seems that aircraft get removed from reflection pass if water depth is < -70
-- hovers randomly do and dont get reflections based on water depth
-- fixed in-engine, seems like a reasonably good fix too, though could be better
-- is checking 5 groundheights within drawradius better than some minor overdraw cause of not-too-high above water ground shit?

-- DONE: increase bumpwaterreflectcubetex size
-- TODO: make lava disable drawing reflections!

-- TODO: shared bins for deferred and forward and maybe even reflection?
-- The sharing could be done on the uniformbin level, and this is quite elegant in general too, as tables are shared by reference....
-- DONE: shared deferred and forward via ultimate cleverness!

-- DONE: Specular highlights should also bloom, not just emissive!

-- TODO: Get BRDFLUT from API_PBR_ENABLER (OR build your own float16 texture)

-- TODO: WE ARE DRAWING ALL IN THE UNITS PASS INSTEAD OF BOTH FEATURE AND UNITS PASS! (can that bite us in the ass?)


-- TODO: Reimplement featureFade, as it can kill perf on heavily forested maps and potatos

-- DONE: GetTexturesKey is probably slow too!

-- TODO: Shadows are 1 drawframe late, maybe update lists in DrawGenesis instead of DrawWorldPreUnit
-- TODO: we need to update things earlier, to get the shadow stuff in on time

-- Done: GetTextures :
-- should return array table instead of hash table
-- fill in unused stuff with 'false' for contiguous array table
-- index -1
-- oddly enough, accessing array tables instead of hash tables is only 25% faster, so the overhead of -1 might not even result in any perf gains

-- Should also get the normalmaps for each unit!
-- PBR textures:
-- uniform sampler2D brdfLUT;			//9
-- uniform sampler2D envLUT;			//10
-- uniform samplerCube reflectTex; 		// 7

-- uniform sampler2D losMapTex;	//8 for features out of los maybe?

-- We also need the skybox cubemap for PBR (samplerCube reflectTex)
-- We also need wrecktex for damaged units!

-- Create a default 'wrecktex' for features too?

-- TODO: Check the double-calls that happens when a unit is destroyed and fucks with out flags on update too

-- DONE:
-- unit uniforms
-- KNOWN BUGS:
-- Unitdestroyed doesnt trigger removal?

--inputs

---------------------------- SHADERUNITUNIFORMS / BITSHADEROPTIONS ---------------------------------------------

-- We can use the SUniformsBuffer vec4 uni[instData.y].userDefined[5] to pass data persistent unit-info
-- floats 0-5 are already in use by HealthBars

local debugmode = false

-- Positive definition IDs are units, negative IDs are features.
local objectDefToUniformBin = {}

-- Factions share the same material options. Specialize the shaders once so
-- the driver can drop unused varyings, samplers and per-fragment branches.
local OPTION_NORMALMAPPING    = 2
local OPTION_VERTEX_AO        = 8
local OPTION_HEALTH_TEXTURING = 128
local OPTION_HEALTH_DISPLACE  = 256
local OPTION_PBROVERRIDE      = 4096
local defaultOptions = OPTION_NORMALMAPPING + OPTION_VERTEX_AO
local uniformBins = {
	unit = {bitOptions = OPTION_VERTEX_AO, constantNormal = true, brightnessFactor = 1.3},
	unit_detail = {bitOptions = defaultOptions, brightnessFactor = 1.3},
	unit_health = {
		bitOptions = defaultOptions + OPTION_HEALTH_TEXTURING + OPTION_HEALTH_DISPLACE,
		brightnessFactor = 1.3,
	},
	feature = {bitOptions = defaultOptions + OPTION_PBROVERRIDE, brightnessFactor = 1.0},
}

local overrideDrawFlags    = {
	[0]  = true, --SO_OPAQUE_FLAG = 1, deferred hack
	[1]  = true, --SO_OPAQUE_FLAG = 1,
	[2]  = true, --SO_ALPHAF_FLAG = 2,
	[4]  = true, --SO_REFLEC_FLAG = 4,
	[8]  = true, --SO_REFRAC_FLAG = 8,
	[16] = true, --SO_SHADOW_FLAG = 16,
}

--implementation
local overrideDrawFlag     = 0
for f, e in pairs(overrideDrawFlags) do
	overrideDrawFlag = overrideDrawFlag + f * (e and 1 or 0)
end
--      deferred    fw  fwrfl  fwrfr  op oprfl  oprfr  shadow
--         0         1    5     9     2    6     10     16
-- deferred is handled by just copying fw
-- refraction and alpha are just dumped
-- local drawBinKeys = {1, 1 + 4, 1 + 8, 2, 2 + 4, 2 + 8, 16}
local drawBinKeys = { 1, 1 + 4, 16 }
local overrideDrawFlagsCombined = {
	[0] = overrideDrawFlags[0],
	[1] = overrideDrawFlags[1],
	[1 + 4] = overrideDrawFlags[1] and overrideDrawFlags[4],
	--[1 + 8] = overrideDrawFlags[1] and overrideDrawFlags[8],
	--[2    ] = overrideDrawFlags[2],
	--[2 + 4] = overrideDrawFlags[2] and overrideDrawFlags[4],
	--[2 + 8] = overrideDrawFlags[2] and overrideDrawFlags[8],
	[16] = overrideDrawFlags[16],
}

local overriddenUnits = {} -- these remain positive, as they are traversed separately
-- local processedUnits = {}

local overriddenFeatures = {} -- this remains positive
-- local processedFeatures = {}

-- This is the main table of all the unit drawbins:
-- It is organized like so:
-- unitDrawBins[drawFlag][shaderID][textureKey] = {
-- textures = {
-- 0 = %586:1 -- in this example, its just texture 1
-- },
-- objects = {
-- 31357 = true
-- 20174 = true
-- 29714 = true
-- 3024 = true
-- 24268 = true
-- 5584 = true
-- 5374 = true
-- 26687 = true
-- },
-- VAO = vao,
-- IBO = ibo,
-- objectsArray = {}, -- {index: objectID}
-- objectsIndex = {}, -- {objectID : index} (this is needed for efficient removal of items, as RemoveFromSubmission takes an index as arg)
-- numobjects = 0,  -- a 'pointer to the end'
-- }

local unitDrawBins

local objectIDtoDefID = {}

local shaders = {}         -- double nested table of {drawflag : {"units":shaderID}}

local modelsVertexVBO = nil
local modelsIndexVBO = nil

local INITIAL_VAO_SIZE = 32

local objectTypeAttribID = 6 -- this is the attribute index for instancedata in our VBO
local instancing = VFS.Include("LuaRules/Gadgets/Include/cus_mesh_instances.lua")
local visibility = VFS.Include("LuaRules/Gadgets/Include/cus_mesh_visibility.lua")

-- Typical call:  if hasbit(x, bit(3)) then ...
local function HasBit(x, p)
	return x % (p + p) >= p
end

local math_bit_and = math.bit_and
-- A draw flag has at most three CUS passes. Build their lists once so
-- mass icon/LOS transitions touch only the passes the object belongs to.
local passes = {}
for mask = 0, 31 do
	local active = {}
	for _, pass in ipairs(drawBinKeys) do
		if overrideDrawFlagsCombined[pass] and math_bit_and(mask, pass) == pass then
			active[#active + 1] = pass
			active[-pass] = true
		end
	end
	passes[mask] = active
end

local featuresDefsWithAlpha = {}

-- Sample shading applies to a whole draw. Keep nanoframes separate even
-- when they share the very same mesh and textures with finished units.
local buildShaders = { unit = "unit_build", unit_detail = "unit_detail_build", unit_health = "unit_health_build" }

local function GetShaderName(objectDefID, building)
	if objectDefID == nil then
		return false
	end
	if objectDefID >= 0 then
		local material = objectDefToUniformBin[objectDefID]
		return building and buildShaders[material] or material
	else
		if featuresDefsWithAlpha[objectDefID] then
			return 'tree'
		else
			return 'feature'
		end
	end
end

------------------------- SHADERS                   ----------------------
------------------------- LOADING OLD CUS MATERIALS ----------------------
local luaShaderDir = "LuaUI/Widgets/Include/"
local LuaShader = VFS.Include(luaShaderDir .. "LuaShader.lua")
local engineUniformBufferDefs = LuaShader.GetEngineUniformBufferDefs()

local QUATERNIONDEFS = LuaShader.GetQuaternionDefs()

local defaultMaterialTemplate
local unitsNormalMapTemplate
local featuresNormalMapTemplate
local treesNormalMapTemplate

function deepcopy(orig)
	local orig_type = type(orig)
	local copy
	if orig_type == 'table' then
		copy = {}
		for orig_key, orig_value in next, orig, nil do
			copy[deepcopy(orig_key)] = deepcopy(orig_value)
		end
		setmetatable(copy, deepcopy(getmetatable(orig)))
	else -- number, string, boolean, etc
		copy = orig
	end
	return copy
end

local function appendShaderDefinitionsToTemplate(template, alldefinitions)
	local copytemplate = deepcopy(template)
	for i, singleShaderDefs in ipairs({ "shaderDefinitions", "deferredDefinitions", "shadowDefinitions",
		"reflectionDefinitions" }) do
		if alldefinitions[singleShaderDefs] then
			if copytemplate[singleShaderDefs] == nil then
				copytemplate[singleShaderDefs] = {}
			end
			for j, defline in ipairs(alldefinitions[singleShaderDefs]) do
				copytemplate[singleShaderDefs][#copytemplate[singleShaderDefs] + 1] = defline
			end
		end
	end
	return copytemplate
end

local itsXmas = false
local function initMaterials()
	defaultMaterialTemplate = VFS.Include("modelmaterials_gl4/defaultMaterialTemplate.lua")
	if itsXmas then
		Spring.Echo("CUS GL4 enabled XMAS mode")
	end


	unitsNormalMapTemplate = appendShaderDefinitionsToTemplate(defaultMaterialTemplate, {
		shaderDefinitions = {
			"#define ENABLE_OPTION_HEALTH_TEXTURING 0",
			-- "#define ENABLE_OPTION_THREADS 1",
			"#define ENABLE_OPTION_HEALTH_DISPLACE 0",
			itsXmas and "#define XMAS 1" or "#define XMAS 0",
		},
		deferredDefinitions = {
			"#define ENABLE_OPTION_HEALTH_TEXTURING 0",
			-- "#define ENABLE_OPTION_THREADS 1",
			"#define ENABLE_OPTION_HEALTH_DISPLACE 0",
			itsXmas and "#define XMAS 1" or "#define XMAS 0",
		},
		shadowDefinitions = {
			itsXmas and "#define XMAS 1" or "",
		},
		reflectionDefinitions = {
			"#define ENABLE_OPTION_HEALTH_TEXTURING 0",
			-- "#define ENABLE_OPTION_THREADS 1",
			"#define ENABLE_OPTION_HEALTH_DISPLACE 0",
			itsXmas and "#define XMAS 1" or "#define XMAS 0",
		},
	})

	featuresNormalMapTemplate = appendShaderDefinitionsToTemplate(defaultMaterialTemplate, {
		shaderDefinitions = {
			"#define USE_LOSMAP",
		},
		deferredDefinitions = {
			"#define USE_LOSMAP",
		},
		shadowDefinitions = {
			--"#define HASALPHASHADOWS",
		},
		reflectionDefinitions = {
			"#define USE_LOSMAP",
		},
	})

	treesNormalMapTemplate = appendShaderDefinitionsToTemplate(defaultMaterialTemplate, {
		shaderDefinitions = {
			"#define USE_LOSMAP",
			"#define HASALPHASHADOWS",
			"#define TREE_RANDOMIZATION",
		},
		deferredDefinitions = {
			"#define USE_LOSMAP",
			"#define HASALPHASHADOWS",
			"#define TREE_RANDOMIZATION",
		},
		shadowDefinitions = {
			"#define HASALPHASHADOWS",
			"#define TREE_RANDOMIZATION",
		},
		reflectionDefinitions = {
			"#define TREE_RANDOMIZATION",
			"#define USE_LOSMAP",
			"#define HASALPHASHADOWS",
		},
	})
end

local DEFAULT_VERSION = [[#version 430 core
	#extension GL_ARB_uniform_buffer_object : require
	#extension GL_ARB_shader_storage_buffer_object : require
	#extension GL_ARB_shading_language_420pack: require
	]]

local function dumpShaderCodeToFile(defs, src, filename) -- no IO in unsynced gadgets :/
	local vsfile = io.open('cus_' .. filename .. ".glsl", "w+")
	vsfile:write(defs .. src)
	vsfile:close()
end

local function dumpShaderCodeToInfolog(defs, src, filename) -- no IO in unsynced gadgets :/
	Spring.Echo(filename)
	Spring.Echo(defs)
	Spring.Echo(src)
end

local function CompileLuaShader(shader, definitions, plugIns, addName, material, rigid)
	--Spring.Echo(" CompileLuaShader",shader, definitions, plugIns, addName)
	if definitions == nil or definitions == {} then
		Spring.Echo(addName, "nul definitions", definitions)
	end
	definitions = definitions or {}

	local hasVersion = false
	if definitions[1] then -- #version must be 1st statement or else AMD throws a fit
		hasVersion = string.find(definitions[1], "#version") == 1
	end

	if not hasVersion then
		table.insert(definitions, 1, DEFAULT_VERSION)
	end

	-- First the default default defs
	-- Match the vertex and fragment interfaces. Only the multisampled
	-- construction program interpolates and shades at each sample location.
	shader.definitions = table.concat(definitions, "\n") .. [[

#ifdef CUS_BUILD_MSAA
#define CUS_SAMPLE sample
#else
#define CUS_SAMPLE
#endif
]]

	-- Then the engineUniformBufferDefs (see LuaShader.lua)
	shader.definitions = shader.definitions .. engineUniformBufferDefs
		.. "\n#define CUS_MATERIAL_OPTIONS " .. material.bitOptions .. "\n"
	if material.constantNormal then
		shader.definitions = shader.definitions .. "#define CUS_CONSTANT_NORMAL\n"
	end

	--// insert small pieces of code named `plugins`
	--// this way we can use a basic shader and add some simple vertex animations etc.
	do
		local function InsertPlugin(str)
			return (plugIns and plugIns[str]) or ""
		end

		if shader.vertex then
			shader.vertex = shader.vertex:gsub("%%%%([%a_]+)%%%%", InsertPlugin)
		end
		if shader.fragment then
			shader.fragment = shader.fragment:gsub("%%%%([%a_]+)%%%%", InsertPlugin)
		end
		if shader.geometry then
			shader.geometry = shader.geometry:gsub("%%%%([%a_]+)%%%%", InsertPlugin)
		end
	end

	for i, program in ipairs({"vertex", "fragment", "geometry"}) do
		if shader[program] then
			shader[program] = shader[program]:gsub("//__QUATERNIONDEFS__",  QUATERNIONDEFS)
		end
	end

	local luaShader = LuaShader(shader, "CUS_" .. addName)
	local compilationResult = luaShader:Initialize()
	if compilationResult ~= true then
		Spring.Echo("Custom Unit Shaders. " .. addName .. " shader compilation failed")
		dumpShaderCodeToInfolog(shader.definitions, shader.vertex, "vs" .. addName)
		dumpShaderCodeToInfolog(shader.definitions, shader.fragment, "fs" .. addName)
		return nil
	end

	-- Keep the regular vertex path free of storage reads and per-vertex
	-- branching, especially during camera motion or unit animation.
	if rigid and visibility.Initialize(shader.definitions, shader.vertex) then
		local params = deepcopy(shader)
		params.definitions = params.definitions .. "#define CUS_PACKED_MESH\n"
		local packed = LuaShader(params, "CUS_" .. addName .. "_packed")
		if packed:Initialize() then luaShader.packed = packed end
	end

	-- LuaShader has already queried the linked program's active uniforms.
	-- The shadow pass, for example, needs only the alpha texture for trees.
	local slots = {}
	for sampler, slot in pairs(shader.uniformInt) do
		if luaShader.uniforms[sampler] then slots[#slots + 1] = slot end
	end
	table.sort(slots)
	luaShader.textureSlots = slots
	return luaShader
end

local function compileMaterialShader(template, name, suffix)
	local material = uniformBins[name == "tree" and "feature" or name]
	name = name .. suffix
	-- Register each successful program immediately so Shutdown can release
	-- a partially compiled material if the driver rejects a later pass.
	local function compile(pass, key, source, defs, plugins, label)
		-- Restrict visibility reuse to opaque forward programs with neither
		-- construction clipping nor damage displacement.
		local rigid = pass == 1 and (key == "unit" or key == "unit_detail")
		local shader = CompileLuaShader(source, defs, plugins, name .. label, material, rigid)
		shaders[pass][key] = shader
		return shader
	end
	if not compile(1, name, template.shader, template.shaderDefinitions, template.shaderPlugins, "_forward")
		or not compile(16, name, template.shadow, template.shadowDefinitions, template.shaderPlugins, "_shadow")
		or not compile(0, name, template.deferred, template.deferredDefinitions, template.shaderPlugins, "_deferred")
		or not compile(5, name, template.reflection, template.reflectionDefinitions, template.shaderPlugins, "_reflection")
	then
		return false
	end
	if material.constantNormal then
		local defs = deepcopy(template.deferredDefinitions)
		defs[#defs + 1] = "#define CUS_LIGHTS_ONLY"
		return compile(0, "lightsOnly" .. suffix, template.deferred, defs, template.shaderPlugins, "_lights")
	end
	return true
end

-- Order of textures in shader:
-- uniform sampler2D texture1;			//0
-- uniform sampler2D texture2;			//1
-- uniform sampler2D normalTex;		//2

-- uniform sampler2D texture1w;		//3
-- uniform sampler2D texture2w;		//4
-- uniform sampler2D normalTexw;		//5

-- uniform sampler2DShadow shadowTex;	//6
-- uniform samplerCube reflectTex;		//7

-- uniform sampler2D losMapTex;	//8

-- uniform sampler2D brdfLUT;			//9
-- uniform sampler2D envLUT;			//10

local textureKeytoSet = {} -- table of {TextureKey : {textureTable}}

local blankNormalMap = "unittextures/blank_normal.dds"

local fastObjectDefIDtoTextureKey = {} -- positive unitDefID or negative featureDefID to texture key

-- Decode only verified solid DDS assets. Other formats, alpha masks and
-- textured overrides keep the sampled material path.
local function solidRGB(path, isNormal)
	if path:sub(-4):lower() ~= ".dds" then return false end
	local data = VFS.LoadFile(path)
	if not data or data:sub(1, 4) ~= "DDS " or #data <= 128 then return false end
	local single = data:sub(13, 20) == "\1\0\0\0\1\0\0\0"
	local format = data:sub(85, 88)
	local offset
	if single and #data == 131 and data:sub(81, 92) == "\64\0\0\0\0\0\0\0\24\0\0\0" then
		-- Uncompressed BGR, e.g. blank_normal.dds.
		local b, g, r = data:byte(129, 131)
		return {r / 255, g / 255, b / 255}
	elseif single and #data == 136 and format == "DXT1" then
		-- Equal BC1 endpoints use index 3 for transparency.
		if data:byte(133) % 4 == 3 then return false end
		offset = 129
	elseif isNormal and format == "DXT5" and #data % 16 == 0 then
		-- Only RGB is used for normals. Check all BC3 blocks, including mips.
		local block = data:sub(129, 144)
		local chunk = block:rep(4096)
		for start = 129, #data, #chunk do
			if data:sub(start, start + #chunk - 1) ~= chunk:sub(1, #data - start + 1) then return false end
		end
		offset = 137
	else
		return false
	end

	-- Identical RGB565 endpoints give one color for every opaque index.
	if data:sub(offset, offset + 1) ~= data:sub(offset + 2, offset + 3) then return false end
	local lo, hi = data:byte(offset, offset + 1)
	local r, g, b = math.floor(hi / 8), (hi % 8) * 8 + math.floor(lo / 32), lo % 32
	return {
		(r * 8 + math.floor(r / 4)) / 255,
		(g * 4 + math.floor(g / 16)) / 255,
		(b * 8 + math.floor(b / 4)) / 255,
	}
end

local function initBinsAndTextures()
	local unitMaterials, constantNormals, constantMaterials = {}, {}, {}
	objectDefToUniformBin, fastObjectDefIDtoTextureKey = {}, {}
	-- All factions reuse textures across many definitions. Cache missing optional
	-- textures too, but only for this initialization so reloads see new files.
	local exists = {}
	local function fileExists(path)
		if exists[path] == nil then
			exists[path] = VFS.FileExists(path)
		end
		return exists[path]
	end

	local function getNormal(params, featureTextures)
		if params.normaltex and fileExists(params.normaltex) then
			return params.normaltex
		end
		if featureTextures and featureTextures.tex1 and featureTextures.tex2 then
			local tex1 = "unittextures/" .. featureTextures.tex1
			if fileExists(tex1) and fileExists("unittextures/" .. featureTextures.tex2) then
				local normal = tex1:gsub("%.", "_normals.")
				if fileExists(normal) then return normal end
				normal = tex1:gsub("%.", "_normal.")
				if fileExists(normal) then return normal end
			end
		end
		return blankNormalMap
	end

	local function getWreckTexture(path, override, normal)
		local wreck
		if override then
			wreck = "unittextures/" .. override
		else
			local base = path:match("(.+)%..+$")
			if not base then return normal end
			wreck = base .. "_wreck.dds"
		end
		return fileExists(wreck) and wreck or normal
	end

	-- Build one binding table per distinct material. The engine's %ID:N
	-- references can use the first definition sharing the model texture pair.
	local brdf, env = GG:GetBrdfTexture(), GG:GetEnvTexture()
	local keys = {}
	local function registerTextures(id, textures, normal, wreck1, wreck2, wreckNormal)
		local info = id > 0 and "$info:los" or "$info"
		local key = table.concat({
			(textures.tex1 or ""):lower(), (textures.tex2 or ""):lower(), normal:lower(),
			wreck1 or "", wreck2 or "", wreckNormal or "", info,
		}, "\0")
		local index = keys[key]
		if not index then
			index = #textureKeytoSet + 1
			keys[key] = index
			textureKeytoSet[index] = {
				[0] = "%" .. id .. ":0",
				[1] = "%" .. id .. ":1",
				[2] = normal,
				[3] = wreck1,
				[4] = wreck2,
				[5] = wreckNormal,
				[6] = "$shadow",
				[7] = "$reflection",
				[8] = info,
				[9] = brdf,
				[10] = env,
			}
		end
		fastObjectDefIDtoTextureKey[id] = index
		return textureKeytoSet[index]
	end

	textureKeytoSet = {}
	Spring.Echo("[CUS GL4] Init Unit bins")
	for unitDefID, unitDef in pairs(UnitDefs) do
		-- Recoil allocates fresh model and customParams tables on every read.
		local model = unitDef.model
		local textures = model and model.textures
		if textures and textures.tex1 and textures.tex2 then
			local params = unitDef.customParams
			local normal = getNormal(params)
			local wreck1 = getWreckTexture("unittextures/" .. textures.tex1, params.wrecktex1, normal)
			local wreck2 = getWreckTexture("unittextures/" .. textures.tex2, params.wrecktex2, normal)
			local wreckNormal = getWreckTexture(normal, nil, normal)
			local hasWreck = wreck1 ~= normal and wreck2 ~= normal and wreckNormal ~= normal
			local binding = registerTextures(unitDefID, textures, normal, wreck1, wreck2, wreckNormal)
			local material = hasWreck and "unit_health" or "unit_detail"
			if not hasWreck then
				local tex2 = textures.tex2
				if constantNormals[normal] == nil then constantNormals[normal] = solidRGB(normal, true) end
				if constantMaterials[tex2] == nil then
					local path = fileExists(tex2) and tex2 or "unittextures/" .. tex2
					constantMaterials[tex2] = solidRGB(path, false)
				end
				if constantNormals[normal] and constantMaterials[tex2] then
					binding.atlasNormal = constantNormals[normal]
					binding.atlasMaterial = constantMaterials[tex2]
					material = "unit"
				end
			end
			objectDefToUniformBin[unitDefID] = material
			unitMaterials[material] = true
		end
	end

	Spring.Echo("[CUS GL4] Init Feature bins")
	for featureDefID, featureDef in pairs(FeatureDefs) do
		local model = featureDef.model
		local textures = model and model.textures
		if textures then
			local normal = getNormal(featureDef.customParams, textures)
			local id = -featureDefID
			objectDefToUniformBin[id] = "feature"
			featuresDefsWithAlpha[id] = true
			registerTextures(id, textures, normal, false, false, false)
		end
	end
	return unitMaterials
end

local firstOpaqueDraw = true

-- Defer visible additions until all draw-flag deltas for this frame have
-- arrived. A zoom change then needs one buffer upload per material, and
-- one allocation at the final capacity instead of repeated VBO rebuilds.
local pendingBins, uploadIDs = {}, {}

local function QueueBin(batch)
	if not batch.queued then
		batch.queued = true
		pendingBins[#pendingBins + 1] = batch
	end
end

local function FlushBin(batch)
	if batch.meshIndices then visibility.Invalidate(batch) end
	local first = batch.firstPending
	batch.firstPending = nil
	local n, ids = batch.numobjects, batch.objectsArray
	-- A swap may disappear again in this frame, e.g. switching to icons.
	-- Only copy surviving slots. For dense changes use one contiguous upload.
	local moved = batch.moved
	if moved and #moved > 0 then
		if n > 0 and n <= batch.maxElements then
			if #moved >= 32 and #moved * 32 >= n then
				if not batch.meshIndices then batch.VAO:ClearSubmission() end
				first = 1
			else
				for i = 1, #moved do
					local index = moved[i]
					local id = ids[index]
					if id and (not first or index < first) then
						if id >= 0 then
							batch.IBO:InstanceDataFromUnitIDs(id, objectTypeAttribID, index - 1)
						else
							batch.IBO:InstanceDataFromFeatureIDs(-id, objectTypeAttribID, index - 1)
						end
					end
				end
			end
		end
		for i = #moved, 1, -1 do moved[i] = nil end
	end
	if not first then return end
	if n > batch.maxElements then
		local capacity = INITIAL_VAO_SIZE
		while capacity < n do capacity = capacity * 2 end
		local vao, ibo = gl.GetVAO(), gl.GetVBO(GL.ARRAY_BUFFER, true)
		ibo:Define(capacity, {{ id = objectTypeAttribID, name = "instData", type = GL.UNSIGNED_INT, size = 4 }})
		vao:AttachVertexBuffer(modelsVertexVBO)
		vao:AttachIndexBuffer(batch.meshIndices or modelsIndexVBO)
		vao:AttachInstanceBuffer(ibo)
		if batch.VAO then batch.VAO:Delete() end
		batch.VAO, batch.IBO, batch.maxElements = vao, ibo, capacity
		first = 1
	end

	local units = ids[first] >= 0
	local append
	if first == n then
		append = units and ids[first] or -ids[first]
	elseif first == 1 and units then
		append = ids
	else
		for i = first, n do
			uploadIDs[i - first + 1] = units and ids[i] or -ids[i]
		end
		append = uploadIDs
	end
	if units then
		batch.IBO:InstanceDataFromUnitIDs(append, objectTypeAttribID, first - 1)
		if not batch.meshIndices then batch.VAO:AddUnitsToSubmission(append) end
	else
		batch.IBO:InstanceDataFromFeatureIDs(append, objectTypeAttribID, first - 1)
		batch.VAO:AddFeaturesToSubmission(append)
	end
	if append == uploadIDs then
		for i = #uploadIDs, 1, -1 do uploadIDs[i] = nil end
	end
end

local function AssignObjectToBin(objectID, objectDefID, flag, building)
	local shader = GetShaderName(objectDefID, building)
	local uniformID = objectDefToUniformBin[objectDefID]
	local key = fastObjectDefIDtoTextureKey[objectDefID]
	local bins = unitDrawBins[flag]
	if not bins[shader] then bins[shader] = {} end
	local materials = bins[shader][uniformID]
	if not materials then
		materials = {}
		bins[shader][uniformID] = materials
		-- Forward and deferred opaque passes use the very same batches.
		if flag == 1 then unitDrawBins[0][shader] = bins[shader] end
	end
	local batch = flag == 1 and objectID >= 0 and materials[-objectDefID] or materials[key]
	if not batch then
		batch = {
			textures = textureKeytoSet[key], objectsArray = {}, objectsIndex = {},
			numobjects = 0, maxElements = 0,
		}
		materials[key] = batch
	end
	if batch.objectsIndex[objectID] then return end
	local n = batch.numobjects + 1
	batch.objectsArray[n], batch.objectsIndex[objectID], batch.numobjects = objectID, n, n
	if not batch.firstPending then
		batch.firstPending = n
		QueueBin(batch)
	end
	if flag == 1 and objectID >= 0 and not batch.meshIndices then
		instancing.Add(materials, key, building and -objectDefID or objectDefID)
	end
end

local function AddObject(objectID, drawFlag, building)
	local objectDefID
	if objectID >= 0 then
		objectDefID = Spring.GetUnitDefID(objectID)
	else
		local featureDefID = Spring.GetFeatureDefID(-objectID)
		if featureDefID then objectDefID = -featureDefID end
	end
	-- Keep the engine's draw mask if the object vanished or has no CUS material.
	if not objectDefID or not fastObjectDefIDtoTextureKey[objectDefID] then return end
	objectIDtoDefID[objectID] = objectDefID

	local active = passes[drawFlag]
	for k = 1, #active do
		AssignObjectToBin(objectID, objectDefID, active[k], building)
	end
	if objectID >= 0 then
		Spring.SetUnitEngineDrawMask(objectID, 255 - overrideDrawFlag) -- ~overrideDrawFlag & 255
		overriddenUnits[objectID] = drawFlag
	else
		if Spring.ValidFeatureID(-1 * objectID) == false then Spring.Echo("Invalid feature for drawmask", objectID,
				objectDefID) end
		Spring.SetFeatureEngineDrawMask(-1 * objectID, 255 - overrideDrawFlag) -- ~overrideDrawFlag & 255
		Spring.SetFeatureNoDraw(-1 * objectID, false)                    -- ~overrideDrawFlag & 255
		Spring.SetFeatureFade(-1 * objectID, true)                       -- ~overrideDrawFlag & 255
		overriddenFeatures[-1 * objectID] = drawFlag
	end
	--overriddenUnits[unitID] = overrideDrawFlag
end

local function RemoveObjectFromBin(objectID, objectDefID, flag, building)
	local materials = unitDrawBins[flag][GetShaderName(objectDefID, building)][objectDefToUniformBin[objectDefID]]
	local batch = flag == 1 and objectID >= 0 and materials[-objectDefID]
		or materials[fastObjectDefIDtoTextureKey[objectDefID]]
	local index = batch.objectsIndex[objectID]
	if not index then return end
	-- Never upload in the middle of a draw-flag delta. The last ID moved
	-- into a hole may itself have already died this frame.
	if not batch.meshIndices then
		if flag == 1 and objectID >= 0 then
			instancing.Remove(building and -objectDefID or objectDefID)
		end
		if not batch.firstPending then
			batch.VAO:RemoveFromSubmission(index - 1)
		elseif index < batch.firstPending then
			-- A previously submitted slot is replaced by a pending instance.
			-- Rebuild the final order once after all changes.
			batch.VAO:ClearSubmission()
			batch.firstPending = 1
		end
	end
	local n = batch.numobjects
	if batch.firstPending == n then batch.firstPending = nil end
	if index ~= n then
		local moved = batch.objectsArray[n]
		batch.objectsArray[index], batch.objectsIndex[moved] = moved, index
		local changes = batch.moved
		if not changes then
			changes = {}
			batch.moved = changes
		end
		changes[#changes + 1] = index
		QueueBin(batch)
	end
	batch.objectsArray[n], batch.objectsIndex[objectID], batch.numobjects = nil, nil, n - 1
end

local function UpdateObject(objectID, drawFlag, building)
	local objectDefID = objectIDtoDefID[objectID]
	local overrides, id = overriddenUnits, objectID
	if objectID < 0 then overrides, id = overriddenFeatures, -objectID end
	local old, new = passes[overrides[id]], passes[drawFlag]
	for i = 1, #old do
		local pass = old[i]
		if not new[-pass] then RemoveObjectFromBin(objectID, objectDefID, pass, building) end
	end
	for i = 1, #new do
		local pass = new[i]
		if not old[-pass] then AssignObjectToBin(objectID, objectDefID, pass, building) end
	end
	overrides[id] = drawFlag
end

local energyGlow = VFS.Include("LuaRules/Gadgets/Include/energy_glow.lua")

-- Faction Construction FX runs entirely in unsynced CUS.
-- Only visible nanoframes occupy slots. Keep selection (6), HSV (8..10)
-- and cloak (12) intact. Slot 7 packs faction + half the actual build
-- progress; static model bounds in slots 13..15 are written once on entry.
local constructionFX = VFS.Include("LuaRules/Gadgets/Include/construction_fx.lua")
local construction, buildIDs, buildValues = {}, {}, {}
local buildModes = { arm = 1, cor = 2, tll = 3, tal = 4, gok = 5, rum = 6 }
local buildDefs, buildUniform = {}, {0}
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local setBuildUniform = gl.SetUnitBufferUniforms
local buildMSAA = Spring.GetConfigInt("MSAALevel", 0) > 1

local function StartConstruction(id, progress)
	local defID = objectIDtoDefID[id]
	local def = buildDefs[defID]
	if not def then
		local ud = UnitDefs[defID]
		-- Some units inherit another faction's customParams. Prefer the
		-- unit prefix, keeping metadata for legacy names such as aach.
		local mode = buildModes[ud.name:sub(1, 3)]
			or buildModes[(ud.customParams.faction or ""):sub(1, 3):lower()]
		local dim = Spring.GetUnitDefDimensions(defID)
		-- Static models sit on the foundation at local Y=0. Buried pieces
		-- must not delay the first visible layer. Some naval structures
		-- start above the origin. Keep the original bounds for mobile units.
		local base = ud.isImmobile and math.max(0, dim.miny) or math.min(0, dim.miny)
		def = {
			mode = mode or 1,
			shared = ud.name == "portal",
			bounds = {base, math.max(1, dim.maxy - base),
				math.max(1, dim.maxx, -dim.minx, dim.maxz, -dim.minz)},
		}
		buildDefs[defID] = def
	end
	local slot = #buildIDs + 1
	buildIDs[slot], construction[id] = id, slot
	-- The portal is shared. Its owner can differ between instances of the same def.
	local mode = def.mode
	if def.shared then
		local team = Spring.GetUnitTeam(id)
		local startID = team and Spring.GetTeamRulesParam(team, "startUnit")
		local commander = startID and UnitDefs[startID]
		if commander then mode = buildModes[commander.name:sub(1, 3)] or mode end
	end
	local value = mode + progress * 0.5
	buildValues[slot], buildUniform[1] = value, value
	setBuildUniform(id, def.bounds, 13)
	setBuildUniform(id, buildUniform, 7)
	if mode == 1 or mode == 4 or mode == 6 then constructionFX.Add(id) end
end

-- Only the opaque world pass can show a halo. Ignore shadow-only and
-- reflection-only flags, even if the model remains in a CUS draw bin.
local function RefreshGlow(id)
	local emitters = energyGlow.defs[objectIDtoDefID[id]]
	if emitters then
		energyGlow.Refresh(id, emitters, not construction[id] and overriddenUnits[id] % 2 == 1)
	end
end

local function ClearConstruction(id, finished)
	if finished then
		-- Change batches once, without returning the model to the engine.
		-- As with visibility changes, uploads wait for DrawWorldPreUnit.
		local defID = objectIDtoDefID[id]
		local active = passes[overriddenUnits[id]]
		for i = 1, #active do
			RemoveObjectFromBin(id, defID, active[i], true)
			AssignObjectToBin(id, defID, active[i], false)
		end
	end
	local slot, last = construction[id], #buildIDs
	local moved = buildIDs[last]
	buildIDs[slot], buildValues[slot], construction[moved] = moved, buildValues[last], slot
	buildIDs[last], buildValues[last], construction[id] = nil, nil, nil
	constructionFX.Remove(id)
	if finished then RefreshGlow(id) end
	if Spring.ValidUnitID(id) then
		buildUniform[1] = 0
		setBuildUniform(id, buildUniform, 7)
	end
end

-- Health is not build progress. Sample once per sim tick, spreading large
-- groups over three ticks. UnitFinished always restores the model immediately.
local function UpdateConstruction(frame)
	local count = #buildIDs
	local stride = count > 384 and 3 or 1
	-- Anchor the rotation to slot numbers even while new builds are added.
	local first = count - ((count - frame) % stride)
	for slot = first, 1, -stride do
		local id = buildIDs[slot]
		local building, progress = spGetUnitIsBeingBuilt(id)
		if building then
			local old = buildValues[slot]
			local value = math.floor(old) + progress * 0.5
			if value ~= old then
				buildValues[slot], buildUniform[1] = value, value
				setBuildUniform(id, buildUniform, 7)
			end
		elseif building == false then
			ClearConstruction(id, true)
		end
	end
end

local function RemoveObject(objectID)
	local objectDefID = objectIDtoDefID[objectID]
	if not objectDefID then return end
	local active = passes[objectID >= 0 and overriddenUnits[objectID] or overriddenFeatures[-objectID]]
	for k = 1, #active do
		RemoveObjectFromBin(objectID, objectDefID, active[k], construction[objectID])
	end
	if energyGlow.defs[objectDefID] then energyGlow.Remove(objectID) end
	if construction[objectID] then ClearConstruction(objectID) end
	objectIDtoDefID[objectID] = nil
	if objectID >= 0 then
		overriddenUnits[objectID] = nil
		Spring.SetUnitEngineDrawMask(objectID, 255)
	else
		overriddenFeatures[-1 * objectID] = nil
		-- processedFeatures[-1 * objectID] = nil
		Spring.SetFeatureEngineDrawMask(-1 * objectID, 255)
	end

	--Spring.Debug.TableEcho(unitDrawBins)
end

local spGetUnitIsCloaked = Spring.GetUnitIsCloaked

local function ProcessUnits(units, drawFlags)
	for i = 1, #units do
		local unitID, flag = units[i], drawFlags[i]
		local previous = overriddenUnits[unitID]
		if flag == 0 or flag >= 32 then
			if previous then RemoveObject(unitID) end
		elseif flag ~= previous then
			-- Only query construction and cloak state for changes that can draw.
			local building, progress = spGetUnitIsBeingBuilt(unitID)
			if (not building or setBuildUniform) and not spGetUnitIsCloaked(unitID) then
				if previous then
					UpdateObject(unitID, flag, construction[unitID])
				else
					AddObject(unitID, flag, building)
					if building and overriddenUnits[unitID] then
						StartConstruction(unitID, progress)
					end
				end
				RefreshGlow(unitID)
			end
		end
	end
end

local function ProcessFeatures(features, drawFlags)
	for i = 1, #features do
		local featureID, flag = features[i], drawFlags[i]
		local previous = overriddenFeatures[featureID]
		-- Negative IDs distinguish features from units. Leave zero to the engine.
		if featureID > 0 and flag ~= previous then
			if flag == 0 or flag >= 32 then
				if previous then RemoveObject(-featureID) end
			elseif previous then
				UpdateObject(-featureID, flag)
			else
				AddObject(-featureID, flag)
			end
		end
	end
end

local shaderOrder = { "tree", "feature", "unit", "unit_detail", "unit_health" }
local regularShaders = #shaderOrder
for i = 1, regularShaders do
	local build = buildShaders[shaderOrder[i]]
	if build then shaderOrder[#shaderOrder + 1] = build end
end
local lightShaders = { unit = "lightsOnly", unit_build = "lightsOnly_build" }
local boundTextures = {}

-- Build a read-only normal lookup once, after Recoil uploads the model VAO.
-- Vertex indices are global, including baseVertex for compact instance meshes.
local normalBuffer
local function generateNormals(vertices, indices)
	local count = vertices:GetBufferSize()
	local indexCount = indices:GetBufferSize()
	assert(count > 0 and indexCount > 0, "Empty model buffers")
	local pass = gl.CreateShader({
		vertex = [=[
			#version 430 core
			layout(location = 0) in vec3 position;
			layout(location = 1) in vec3 normal;
			flat out int missingIndex;
			void main() {
				missingIndex = dot(normal, normal) < 1e-8 ? gl_VertexID : -1;
				gl_Position = vec4(position, 1.0);
			}
		]=],
		geometry = [=[
			#version 430 core
			layout(triangles) in;
			layout(points, max_vertices = 1) out;
			flat in int missingIndex[];
			layout(std430, binding = 6) buffer Normals { uint packedN[]; };
			void main() {
				if (max(missingIndex[0], max(missingIndex[1], missingIndex[2])) < 0) return;
				vec3 a = gl_in[0].gl_Position.xyz;
				vec3 n = cross(gl_in[1].gl_Position.xyz - a, gl_in[2].gl_Position.xyz - a);
				float area2 = dot(n, n);
				if (area2 < 1e-20) return;

				// Rank by area exponent. Atomic max breaks ties deterministically
				// and ignores duplicate triangles from the shatter index ranges.
				uint rank = floatBitsToUint(area2) >> 23;
				uint value = packSnorm4x8(vec4(n * inversesqrt(area2), 0.0)) | (rank << 24);
				for (int i = 0; i < 3; ++i) {
					int id = missingIndex[i];
					if (id >= 0 && id < packedN.length()) atomicMax(packedN[id], value);
				}
			}
		]=],
	})
	assert(pass, gl.GetShaderLog())
	local vao = gl.GetVAO()
	vao:AttachVertexBuffer(vertices)
	vao:AttachIndexBuffer(indices)
	-- Each uvec4 holds four packed normals, one uint per model vertex.
	local buffer = gl.GetVBO(GL.SHADER_STORAGE_BUFFER, false)
	buffer:Define(math.ceil(count / 4), {{id = 0, type = GL.UNSIGNED_INT_VEC4, size = 1}})
	buffer:Clear()
	buffer:BindBufferRange(6)
	gl.UseShader(pass)
	vao:DrawElements(GL.TRIANGLES, indexCount)
	gl.UseShader(0)
	gl.MemoryBarrier(GL.SHADER_STORAGE_BARRIER_BIT)
	buffer:UnbindBufferRange(6)
	gl.DeleteShader(pass)
	vao:Delete()
	Spring.Echo("[CUS GL4] Normal buffer ready", count, "vertices", select(3, buffer:GetBufferSize()), "bytes")
	return buffer
end

local function UseMaterial(shader, drawPass, uniformBinID)
	gl.UseShader(shader.shaderObj)
	local uniforms = shader.uniforms
	if uniforms.drawPass then gl.UniformInt(uniforms.drawPass.location, drawPass) end
	if uniforms.brightnessFactor then
		gl.Uniform(uniforms.brightnessFactor.location, uniformBins[uniformBinID].brightnessFactor)
	end
end

local function SetAtlas(uniforms, textures)
	if uniforms.atlasNormal then
		local rgb = textures.atlasNormal
		gl.Uniform(uniforms.atlasNormal.location, rgb[1], rgb[2], rgb[3])
	end
	if uniforms.atlasMaterial then
		local rgb = textures.atlasMaterial
		gl.Uniform(uniforms.atlasMaterial.location, rgb[1], rgb[2], rgb[3])
	end
end

local function UsePackedMesh(shader, batch, uniformBinID)
	UseMaterial(shader, 1, uniformBinID)
	if batch.textures.atlasNormal then SetAtlas(shader.uniforms, batch.textures) end
	if shader.uniforms.packedBase then gl.UniformInt(shader.uniforms.packedBase.location, batch.meshBase) end
end

local function ExecuteDrawPass(drawPass)
	if drawPass == 1 and instancing.pending then
		instancing.Update(modelsVertexVBO, modelsIndexVBO, objectIDtoDefID, FlushBin, debugmode)
	end
	local batches, units, shaderswaps = 0, 0, 0
	local buildClip = false
	-- Mesh capture also uses binding 6, so bind only after instancing.Update.
	if not normalBuffer then normalBuffer = generateNormals(modelsVertexVBO, modelsIndexVBO) end
	normalBuffer:BindBufferRange(6)
	local bins = unitDrawBins[drawPass]
	local clip = HasBit(drawPass, 4) or HasBit(drawPass, 8)
	-- Many models have open surfaces (rotors, barrels, fins). Keep both sides.
	gl.Culling(false)
	if clip then gl.ClipDistance(2, true) end
	for i = 1, buildIDs[1] and #shaderOrder or regularShaders do
		local shaderName = shaderOrder[i]
		local data = bins[shaderName]
		if data then
			local program = shaderName
			if drawPass == 0 and lightShaders[shaderName] and Script.LuaUI("CUSLightsOnly")
					and Script.LuaUI.CUSLightsOnly() then
				program = lightShaders[shaderName]
			end
			local shader = shaders[drawPass][program]
			local slots = shader.textureSlots
			local active = false
			for uniformBinID, materials in pairs(data) do
				for _, batch in pairs(materials) do
					if batch.numobjects > 0 then
						if not active then
							-- Only forward build shaders write the construction clip plane.
							local clipFront = buildMSAA and drawPass == 1 and i > regularShaders
							if clipFront ~= buildClip then
								gl.ClipDistance(1, clipFront)
								buildClip = clipFront
							end
							UseMaterial(shader, drawPass, uniformBinID)
							active = true
							shaderswaps = shaderswaps + 1
						end
						if batch.textures.atlasNormal then SetAtlas(shader.uniforms, batch.textures) end
						for i = 1, #slots do
							local slot = slots[i]
							local texture = batch.textures[slot]
							if boundTextures[slot] ~= texture then
								gl.Texture(slot, texture or false)
								boundTextures[slot] = texture
							end
						end
						if batch.meshIndices then
							if not visibility.Draw(batch, shader, uniformBinID, UsePackedMesh) then
								batch.VAO:DrawElements(GL.TRIANGLES, batch.meshCount, batch.meshOffset, batch.numobjects, batch.meshBase)
							end
						else
							batch.VAO:Submit()
						end
						batches = batches + 1
						units = units + batch.numobjects
					end
				end
			end
		end
	end
	if buildClip then gl.ClipDistance(1, false) end
	if shaderswaps > 0 then gl.UseShader(0) end
	for slot in pairs(boundTextures) do
		gl.Texture(slot, false)
		boundTextures[slot] = nil
	end
	if clip then gl.ClipDistance(2, false) end
	normalBuffer:UnbindBufferRange(6)
	return batches, units, shaderswaps
end

local destroyedUnitIDs = {} -- maps unitID to drawflag
local destroyedUnitDrawFlags = {}
local numdestroyedUnits = 0

local destroyedFeatureIDs = {}
local destroyedFeatureDrawFlags = {}
local numdestroyedFeatures = 0

local collectVisible = false
local function initGL4()
	if unitDrawBins then return end

	shaders[0] = {}
	for k = 1, #drawBinKeys do
		local flag = drawBinKeys[k]
		shaders[flag] = {}
	end

	unitDrawBins = {
		[0] = {}, -- deferred opaque
		[1] = {}, -- forward  opaque
		[1 + 4] = {}, -- forward  opaque + reflection
		[1 + 8] = {}, -- forward  opaque + refraction
		[2] = {}, -- alpha
		[2 + 4] = {}, -- alpha + reflection
		[2 + 8] = {}, -- alpha + refraction
		[16] = {}, -- shadow
	}
	Spring.Echo("[CUS GL4] Initializing materials")
	initMaterials()

	Spring.Echo("[CUS GL4] Initializing bins")
	local unitMaterials = initBinsAndTextures()
	Spring.Echo("[CUS GL4] Compiling Shaders")
	-- Keep the expensive clipping path out of normal unit programs. Compile
	-- both up front so the first construction never stalls the render loop.
	local define = {"#define CUS_CONSTRUCTION"}
	local buildTemplate = setBuildUniform and appendShaderDefinitionsToTemplate(unitsNormalMapTemplate, {
		shaderDefinitions = define, deferredDefinitions = define,
		shadowDefinitions = define, reflectionDefinitions = define,
	})
	-- Only the forward pass targets the multisampled screen.
	if buildTemplate and buildMSAA then
		local forward = buildTemplate.shaderDefinitions
		forward[#forward + 1] = "#define CUS_BUILD_MSAA"
	end
	for material in pairs(unitMaterials) do
		if not compileMaterialShader(unitsNormalMapTemplate, material, "")
			or (buildTemplate and not compileMaterialShader(buildTemplate, material, "_build")) then
			return gadgetHandler:RemoveGadget()
		end
	end
	if not compileMaterialShader(featuresNormalMapTemplate, "feature", "")
		or not compileMaterialShader(treesNormalMapTemplate, "tree", "") then
		return gadgetHandler:RemoveGadget()
	end

	modelsVertexVBO = gl.GetVBO(GL.ARRAY_BUFFER, false)
	modelsIndexVBO = gl.GetVBO(GL.ELEMENT_ARRAY_BUFFER, false)

	if modelsVertexVBO == nil or modelsIndexVBO == nil then
		Spring.Echo("CUS GL4 failed to initialize VBO, exiting")
		gadgetHandler:RemoveGadget()
		return
	end

	modelsVertexVBO:ModelsVBO()
	modelsIndexVBO:ModelsVBO()

	Spring.Echo("[CUS GL4] Collecting units")
	energyGlow.Initialize(QUATERNIONDEFS)
	collectVisible = true
	Spring.Echo("[CUS GL4] Ready")
end

local function tableEcho(data, name, indent, tableChecked)
	name = name or "TableEcho"
	indent = indent or ""
	if not tableChecked and type(data) ~= "table" then
		Spring.Echo(indent .. name, data)
		return
	end
	if type(name) == "table" then
		name = '<table>'
	end
	Spring.Echo(indent .. name .. " = {")
	local newIndent = indent .. "    "
	for name, v in pairs(data) do
		local ty = type(v)
		if ty == "table" then
			tableEcho(v, name, newIndent, true)
		elseif ty == "boolean" then
			Spring.Echo(newIndent .. name .. " = " .. (v and "true" or "false"))
		elseif ty == "string" or ty == "number" then
			Spring.Echo(newIndent .. name .. " = " .. v)
		else
			Spring.Echo(newIndent .. name .. " = ", v)
		end
	end
	Spring.Echo(indent .. "},")
end

function gadget:GameFrame(n)
	if buildIDs[1] then UpdateConstruction(n) end
	energyGlow.GameFrame()
	if not itsXmas and SYNCED.itsXmas then
		itsXmas = true
		-- Rebuild seasonal materials without registering the chat actions twice.
		gadget:Shutdown()
		initGL4()
	end
end

local function DebugCUSGL4(optName, line, words, playerID)
	if playerID ~= Spring.GetMyPlayerID() then
		return
	end
	debugmode = not debugmode
	Spring.Echo("[CustomUnitShadersGL4] Debugmode set to", debugmode)
end

local function DumpCUSGL4(optName, line, words, playerID)
	if playerID ~= Spring.GetMyPlayerID() then
		return
	end
	Spring.Echo("[CustomUnitShadersGL4] Dumping unit bins:", debugmode)

	if unitDrawBins == nil then return end
	for drawflag, bin in pairs(unitDrawBins) do
		Spring.Echo(string.format("%i = { -- drawFlag", drawflag))
		for shadername, uniformbin in pairs(bin) do
			Spring.Echo(string.format("  %s = { -- shadername", shadername))
			for uniformbinid, texandobjset in pairs(uniformbin) do
				Spring.Echo(string.format("    %s = { -- uniformbin", uniformbinid))
				for texturekey, minibin in pairs(texandobjset) do
					Spring.Echo(string.format("      %i = { -- textureset", texturekey))
					for minibinattr, minibinvalue in pairs(minibin) do
						if type(minibinvalue) == "table" then
							Spring.Echo(string.format("        %s = {", minibinattr))
							if minibinattr == "objectsIndex" then
								for k, v in pairs(minibinvalue) do
									local objdefname = (k >= 0 and Spring.GetUnitDefID(k) and UnitDefs[Spring.GetUnitDefID(k)].name) or
									(Spring.GetFeatureDefID(-1 * k) and FeatureDefs[Spring.GetFeatureDefID(-1 * k)].name) or
									"???"
									Spring.Echo(string.format("          %i = %i, --(%s)", k, v, objdefname))
								end
							elseif minibinattr == "objectsArray" then
								for k, v in pairs(minibinvalue) do
									local objdefname = (v >= 0 and Spring.GetUnitDefID(v) and UnitDefs[Spring.GetUnitDefID(v)].name) or
									(Spring.GetFeatureDefID(-1 * v) and FeatureDefs[Spring.GetFeatureDefID(-1 * v)].name) or
									"???"
									Spring.Echo(string.format("          %i = %i, --(%s)", k, v, objdefname))
								end
							else
								for k, v in pairs(minibinvalue) do
									Spring.Echo(string.format("          %s = %s,", tostring(k), tostring(v)))
								end
							end
							Spring.Echo("        },")
						else
							Spring.Echo(string.format("        %s = %s,", tostring(minibinattr), tostring(minibinvalue)))
						end
					end
					Spring.Echo("      },")
				end
				Spring.Echo("    },")
			end
			Spring.Echo("  },")
		end
		Spring.Echo("},")
	end
end


local function MarkBinCUSGL4(optName, line, words, playerID)
	if (playerID ~= Spring.GetMyPlayerID()) then
		return
	end
	Spring.Echo("[CustomUnitShadersGL4] Marking Bins", optName, line, words, playerID)
	local passnum = tonumber(line)
	if passnum == nil then return end

	local function markBin(drawPass)
		local count = 0
		local bin = unitDrawBins[drawPass]
		for shadername, uniformbin in pairs(bin) do
			for uniformbinid, texandobjset in pairs(uniformbin) do
				for texturekey, minibin in pairs(texandobjset) do
					for objectID, _ in pairs(minibin.objectsIndex) do
						local px, py, pz
						if objectID > 0 then
							px, py, pz = Spring.GetUnitPosition(objectID)
						else
							px, py, pz = Spring.GetFeaturePosition(-1 * objectID)
						end
						if px then
							Spring.MarkerAddPoint(px, py, pz,
								tostring(drawPass) .. "/" ..
								tostring(shadername) .. "/" ..
								tostring(uniformbinid) .. "/" ..
								tostring(texturekey) .. "/" ..
								tostring(objectID))
							count = count + 1
						end
					end
				end
			end
		end
		Spring.Echo("Added markers for", count, "units in drawPass", drawPass)
	end

	markBin(passnum)
end

function gadget:Initialize()
	gadgetHandler:AddChatAction("debugcusgl4", DebugCUSGL4)
	gadgetHandler:AddChatAction("dumpcusgl4", DumpCUSGL4)
	gadgetHandler:AddChatAction("markbincusgl4", MarkBinCUSGL4)
	initGL4()
end

function gadget:Shutdown()
	if debugmode then tableEcho(unitDrawBins, 'unitDrawBins') end

	for i = #buildIDs, 1, -1 do ClearConstruction(buildIDs[i]) end
	if normalBuffer then normalBuffer:Delete() normalBuffer = nil end
	energyGlow.Shutdown()
	constructionFX.Shutdown()
	-- All VAOs are discarded together. Skip per-object swaps and uploads.
	for id in pairs(overriddenUnits) do Spring.SetUnitEngineDrawMask(id, 255) end
	for id in pairs(overriddenFeatures) do Spring.SetFeatureEngineDrawMask(id, 255) end
	overriddenUnits, overriddenFeatures, objectIDtoDefID = {}, {}, {}
	pendingBins, uploadIDs = {}, {}
	destroyedUnitIDs, destroyedUnitDrawFlags, numdestroyedUnits = {}, {}, 0
	destroyedFeatureIDs, destroyedFeatureDrawFlags, numdestroyedFeatures = {}, {}, 0
	visibility.Reset()
	instancing.Reset()
	-- Release even programs that never received any units.
	for _, programs in pairs(shaders) do
		for _, shader in pairs(programs) do
			if shader.packed then shader.packed:Finalize() end
			shader:Finalize()
		end
	end
	shaders = {}
	modelsVertexVBO = nil
	modelsIndexVBO = nil

	unitDrawBins = nil
end

local function UpdateUnit(unitID, flag)
	if not unitDrawBins then return end
	numdestroyedUnits = numdestroyedUnits + 1
	destroyedUnitIDs[numdestroyedUnits] = unitID
	destroyedUnitDrawFlags[numdestroyedUnits] = flag or 0
end

function gadget:UnitDestroyed(unitID)
	--UpdateUnit(unitID, 0) -- having this here means that dying units lose CUS, RenderUnitDestroyed _should_ be fine
end

function gadget:RenderUnitDestroyed(unitID, unitDefID)
	UpdateUnit(unitID, 0)
end

function gadget:UnitFinished(unitID)
	-- LuaRules receives enemy finishes too. Only move tracked instances.
	if construction[unitID] then
		ClearConstruction(unitID, true)
		return
	end
	UpdateUnit(unitID, Spring.GetUnitDrawFlag(unitID))
end

local function RefreshUnit(_, unitID)
	local flag = Spring.GetUnitDrawFlag(unitID)
	if flag and flag > 0 and flag < 32 then
		UpdateUnit(unitID, 0)
		UpdateUnit(unitID, flag)
	end
end

-- Both ownership changes and reverse construction can keep the same draw flags.
gadget.UnitGiven = RefreshUnit
gadget.UnitReverseBuilt = RefreshUnit

function gadget:UnitCloaked(unitID)
	UpdateUnit(unitID, 0)
end

function gadget:UnitDecloaked(unitID)
	UpdateUnit(unitID, Spring.GetUnitDrawFlag(unitID))
end

function gadget:FeatureDestroyed(featureID)
	if not unitDrawBins then return end
	numdestroyedFeatures = numdestroyedFeatures + 1
	destroyedFeatureIDs[numdestroyedFeatures] = featureID
	destroyedFeatureDrawFlags[numdestroyedFeatures] = 0
end

function gadget:UnitStunned(unitID)
	RefreshGlow(unitID)
end

function gadget:DrawGenesis()
	visibility.Update()
end

function gadget:ViewResize()
	visibility.Invalidate()
	energyGlow.ViewResize()
end

function gadget:DrawScreenEffects()
	energyGlow.DrawLights()
end

function gadget:DrawWorld()
	energyGlow.Draw()
	if buildIDs[1] then constructionFX.Draw() end
end

function gadget:DrawWorldPreUnit()
	if unitDrawBins == nil then return end

	-- Recoil reports changes against the previous draw frame only.
	local units, drawFlagsUnits, features, drawFlagsFeatures
	if collectVisible then
		-- A reload can happen before Recoil calculates the next frame.
		-- Seed the current view once, including unchanged visible units.
		units, drawFlagsUnits = Spring.GetRenderUnits(31, true)
		features, drawFlagsFeatures = Spring.GetRenderFeatures(31, true)
		collectVisible = false
	else
		units, drawFlagsUnits = Spring.GetRenderUnitsDrawFlagChanged(true)
		-- Large LUPS batches use these same unsynced IDs. A camera jump
		-- is cheaper to query locally than to copy across Lua states.
		if #units <= 128 and Script.LuaUI("Lups_RenderChanges") then
			Script.LuaUI.Lups_RenderChanges(units)
		end
		features, drawFlagsFeatures = Spring.GetRenderFeaturesDrawFlagChanged(true)
	end
	if debugmode and (#destroyedUnitIDs > 0 or #units > 0) then Spring.Echo("Processing", #units, #destroyedUnitIDs) end
	if numdestroyedUnits > 0 then
		ProcessUnits(destroyedUnitIDs, destroyedUnitDrawFlags)
		for i = numdestroyedUnits, 1, -1 do
			destroyedUnitIDs[i] = nil
			destroyedUnitDrawFlags[i] = nil
		end
		numdestroyedUnits = 0
	end

	if numdestroyedFeatures > 0 then
		ProcessFeatures(destroyedFeatureIDs, destroyedFeatureDrawFlags)
		for i = numdestroyedFeatures, 1, -1 do
			destroyedFeatureIDs[i] = nil
			destroyedFeatureDrawFlags[i] = nil
		end
		numdestroyedFeatures = 0
	end

	if #units > 0 then ProcessUnits(units, drawFlagsUnits) end
	if #features > 0 then ProcessFeatures(features, drawFlagsFeatures) end
	for i = 1, #pendingBins do
		FlushBin(pendingBins[i])
		pendingBins[i].queued = nil
		pendingBins[i] = nil
	end
end

local lastSunChanged = -1
function gadget:SunChanged()
  local df = Spring.GetDrawFrame()
  if df == lastSunChanged then return end
  lastSunChanged = df

  local nightFactor = 1.0
  local nf = GG and GG.NightFactor
  if nf and nf.red and nf.green and nf.blue then
    nightFactor = (nf.red + nf.green + nf.blue) * (1.0 / 3.0)
  end

  uniformBins.feature.brightnessFactor = 1.3 * nightFactor
end

local function drawPassBitsToNumber(opaquePass, deferredPass, drawReflection, drawRefraction)
	local drawPass = 0
	if deferredPass then return drawPass end

	if opaquePass then
		drawPass = drawPass + 1
	else
		drawPass = drawPass + 2
	end

	if drawReflection then
		drawPass = drawPass + 4
	end

	if drawRefraction then
		drawPass = drawPass + 8
	end
	return drawPass
end

function gadget:DrawOpaqueUnitsLua(deferredPass, drawReflection, drawRefraction)
	if unitDrawBins == nil then return end
	if firstOpaqueDraw then
		Spring.Echo("[CUS GL4] First opaque draw")
		firstOpaqueDraw = false
	end
	local drawPass = drawPassBitsToNumber(true, deferredPass, drawReflection, drawRefraction)
	local batches, units = ExecuteDrawPass(drawPass)
end

function gadget:DrawAlphaUnitsLua(drawReflection, drawRefraction)
	if unitDrawBins == nil then return end
	local drawPass = drawPassBitsToNumber(false, false, drawReflection, drawRefraction)
	--local batches, units = ExecuteDrawPass(drawPass)
end

function gadget:DrawOpaqueFeaturesLua(deferredPass, drawReflection, drawRefraction)
	if unitDrawBins == nil then return end
	local drawPass = drawPassBitsToNumber(true, deferredPass, drawReflection, drawRefraction)
	--local batches, units = ExecuteDrawPass(drawPass)
end

function gadget:DrawAlphaFeaturesLua(drawReflection, drawRefraction)
	if unitDrawBins == nil then return end
	local drawPass = drawPassBitsToNumber(true, false, drawReflection, drawRefraction)
	--local batches, units = ExecuteDrawPass(drawPass)
end

function gadget:DrawShadowUnitsLua()
	if unitDrawBins == nil then return end
	local batches, units = ExecuteDrawPass(16)
end

function gadget:DrawShadowFeaturesLua() -- These are drawn together with units
	if unitDrawBins == nil then return end
	--ExecuteDrawPass(16)

end
