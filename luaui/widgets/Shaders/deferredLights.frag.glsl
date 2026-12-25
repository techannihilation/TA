// Adapted from Peter Sarkozy (Beherith)'s TechA deferred lighting, GPL v2.
in vec2 uv;
flat in vec4 tint;
layout(location = 0) out vec4 fragColor;

#ifdef GLOW
layout(binding = 0) uniform sampler2D glow;

void main() {
    fragColor = texture(glow, uv) * tint;
}
#else
layout(binding = 0) uniform sampler2D modelNormals;
layout(binding = 1) uniform sampler2D modelDepth;
layout(binding = 2) uniform sampler2D mapNormals;
layout(binding = 3) uniform sampler2D mapDepth;
layout(binding = 4) uniform sampler2D modelExtra;
flat in vec4 light;
#ifdef ENERGY_GLOW
uniform vec4 energyParams;
#endif
#ifdef BEAM
flat in vec3 segment;
#endif

void main() {
    float depth = texture(mapDepth, uv).x;
#ifdef ENERGY_GLOW
    bool depthOnly = energyParams.w > 0.5;
#else
    const bool depthOnly = false;
#endif
    float unitDepth = depthOnly ? depth : texture(modelDepth, uv).x;
    bool model = false;
    float specular = 1.0;
    if (unitDepth < depth) {
        vec4 extra = texture(modelExtra, uv) * 2.0 - 1.0;
        if (extra.a > 0.5) {
            depth = unitDepth;
            model = true;
            specular += 2.0 * extra.g;
        }
    }

#ifndef CLIP_CONTROL
    depth = depth * 2.0 - 1.0;
#endif
    vec4 world = cameraViewProjInv * vec4(uv * 2.0 - 1.0, depth, 1.0);
    vec3 pos = world.xyz / world.w;
    // At tactical zoom reconstruct the visible surface from forward depth.
    // Evaluate derivatives before the distance discard, including helper pixels.
    vec3 normal;
    if (depthOnly) {
        vec3 n = cross(dFdx(pos), dFdy(pos));
        normal = n * inversesqrt(max(dot(n, n), 1e-12));
    }
    vec3 delta = light.xyz - pos;
#ifdef BEAM
    float t = clamp(-dot(delta, segment) / max(dot(segment, segment), 1e-8), 0.0, 1.0);
    delta += segment * t;
#endif
    float distSq = dot(delta, delta);
    if (distSq >= 0.49 * light.w * light.w || pos.y <= -50.0) discard;

    if (!depthOnly)
        normal = (model ? texture(modelNormals, uv).xyz : texture(mapNormals, uv).xyz) * 2.0 - 1.0;
    vec3 dir = delta * inversesqrt(max(distSq, 1e-12));
    float diffuse = max(0.0, dot(normalize(normal), dir));
    if (dot(normal, dir) > 0.02) {
        vec3 viewDir = normalize(cameraViewInv[3].xyz - pos);
        float gloss = max(0.0, dot(reflect(-dir, normal), viewDir));
#ifdef ENERGY_GLOW
        specular *= 0.71 * pow(gloss, 8.0);
#else
        specular *= 0.5 * pow(gloss, 8.0);
#endif
    } else {
        specular = 0.0;
    }
    float d = sqrt(distSq) / light.w;
    float attenuation = max(0.0, 0.7 - 0.3 * d - d * d);
    float intensity = (diffuse + specular) * attenuation * attenuation;
#ifdef ENERGY_GLOW
    intensity *= sqrt(sqrt(attenuation)); // Total falloff exponent 2.25
#endif
    intensity *= clamp((pos.y + 50.0) * 0.02, 0.0, 1.0);
    fragColor = vec4(tint.rgb * intensity * (model ? 1.5 : 1.0), 1.0);
}
#endif
