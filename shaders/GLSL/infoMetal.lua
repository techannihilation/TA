-- Recoil reloads this shader on entering metal view. Its Lua environment
-- has no mod options, so LuaRules supplies the mode via the in-memory overlay.
local mode = Spring.GetConfigInt("TAResourceDisplay", 0)
local path = "shaders/GLSL/infoMetal.lua"
if mode == 0 then
    return VFS.Include(path, nil, VFS.MAP .. VFS.BASE)
end

local shader = VFS.Include(path, nil, VFS.BASE)
shader.textures[2] = "$pub:taDeposits"
if mode == 2 then
    shader.textures[3] = "$pub:taScouted"
    shader.definitions[#shader.definitions + 1] = "\n#define TA_FOG\n"
end
-- Replace only the distribution sample. Retain the engine's LOS-filtered
-- extraction, colour conversion and quality settings.
local lookup = [[
uniform sampler2D tex2;
#ifdef TA_FOG
uniform sampler2D tex3;
#endif
vec4 knownMetal(vec2 uv) {
    vec2 patchData = texture2D(tex2, uv).rg;
    if (patchData.g > 0.0) return vec4(patchData.r, 0.0, 0.0, 1.0);
#ifdef TA_FOG
    ivec2 dims = textureSize(tex3, 0);
    if (texelFetch(tex3, clamp(ivec2(uv * vec2(dims)), ivec2(0), dims - 1), 0).r < 0.5) return vec4(0.0);
#endif
    // Linear interpolation against an unexplored neighbour can expose metal.
    ivec2 size = textureSize(tex0, 0);
    return texelFetch(tex0, clamp(ivec2(uv * vec2(size)), ivec2(0), size - 1), 0);
}
]]
shader.fragment = shader.fragment:gsub("texture2D%(tex0, texCoord%)", "knownMetal(texCoord)")
shader.fragment = shader.fragment:gsub("void main%(%s*%)", lookup .. "void main()")
return shader
