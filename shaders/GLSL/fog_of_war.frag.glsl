// The map's artwork may contain deposits, terrain decals or baked features.
// The initial start box therefore shows relief computed only from elevation.
uniform sampler2D history;
uniform sampler2D groundLOS;
uniform sampler2D elevation;
uniform sampler2D source;
uniform vec2 mapSize;
uniform float cellSize;
uniform vec4 startBox;
uniform int started;
uniform int overview;
in vec2 uv;
out vec4 fogColor;

#ifdef WORLD
uniform sampler2D sceneDepth;
uniform mat4 inverseViewProjection;
uniform mat4 viewProjection;
uniform vec3 eye;
#endif

vec3 topography(vec2 position) {
    vec2 sampleSize = 1.0 / vec2(textureSize(elevation, 0));
    vec2 st = (position / 8.0 + 0.5) * sampleSize;
    float h = textureLod(elevation, st, 0.0).r;
    vec2 dx = vec2(sampleSize.x, 0.0);
    vec2 dz = vec2(0.0, sampleSize.y);
    float slopeX = textureLod(elevation, st - dx, 0.0).r - textureLod(elevation, st + dx, 0.0).r;
    float slopeZ = textureLod(elevation, st - dz, 0.0).r - textureLod(elevation, st + dz, 0.0).r;
    vec3 n = normalize(vec3(slopeX, 16.0, slopeZ));
    float light = clamp(dot(n, vec3(-0.49, 0.72, -0.49)), 0.0, 1.0);
    vec3 land = mix(vec3(0.31, 0.40, 0.34), vec3(0.64, 0.62, 0.54), smoothstep(0.0, 350.0, h));
    vec3 sea = mix(vec3(0.07, 0.18, 0.28), vec3(0.18, 0.42, 0.49), smoothstep(-90.0, 0.0, h));
    return (h < 0.0 ? sea : land) * (0.49 + 0.68 * light);
}

void main() {
#ifdef WORLD
    // Both samples refer to the same pixel. Unchanged terrain always receives
    // the mask, irrespective of how much depth varies across its MSAA samples.
    ivec2 pixel = ivec2(uv * vec2(textureSize(source, 0)));
    float depth = texelFetch(source, pixel, 0).r;
    float scene = texelFetch(sceneDepth, pixel, 0).r;
#if CLIP_ZERO_TO_ONE
    float z = depth;
#else
    float z = depth * 2.0 - 1.0;
#endif
    vec4 projected = inverseViewProjection * vec4(uv * 2.0 - 1.0, z, 1.0);
    vec3 ground = projected.xyz / projected.w;
    vec3 ray = ground - eye;
    vec2 plane = eye.xz + ray.xz * (-eye.y / min(ray.y, -0.001));
    bool sky = depth >= 1.0;
    bool underwater = !sky && ground.y < 0.0 && eye.y > 0.0;
    if (underwater) {
        ground = vec3(plane.x, 0.0, plane.y);
        vec4 water = viewProjection * vec4(ground, 1.0);
        float surface = water.z / water.w;
#if !CLIP_ZERO_TO_ONE
        surface = surface * 0.5 + 0.5;
#endif
        depth = min(depth, surface);
    }
    // Refractive water can write its own depth. Only models in front of
    // the surface (including aircraft over unexplored ground) bypass fog.
    float slope = fwidth(depth);
    bool foreground = scene < depth - (underwater ? slope + 0.0000002 : 0.0);
    vec2 position = ground.xz;
#else
    vec2 position = uv * mapSize;
#endif
    vec2 gridUV = position / mapSize;
    ivec2 cell = clamp(ivec2(floor(position / cellSize)), ivec2(0), textureSize(history, 0) - 1);
    bool preview = all(greaterThanEqual(position, startBox.xy)) && all(lessThan(position, startBox.zw));
    bool known = texelFetch(history, cell, 0).r > 0.5;
#ifdef WORLD
    // Hide the elevation-dependent silhouette at the edges of an unknown
    // map. Only its rectangular footprint at sea level should be visible.
    vec2 edge = min(plane, mapSize - plane) / max(fwidth(plane), vec2(0.001));
    float border = min(edge.x, edge.y);
    if (foreground) discard;
    if (sky || (!known && !preview)) {
        vec3 outside = vec3(0.026, 0.041, 0.055);
        vec3 color = mix(outside, vec3(0.0), smoothstep(-1.0, 0.0, border));
        if (ray.y < 0.0) color += (1.0 - smoothstep(0.0, 1.4, abs(border))) * vec3(0.28, 0.38, 0.41);
        fogColor = vec4(color, 1.0);
        return;
    }
#endif
    // Feather toward the *inside* of explored cells. An unscouted texel
    // never passes through the underlying map texture, even at a corner.
    float interior = known ? smoothstep(0.50, 0.99, textureLod(history, gridUV, 0.0).r) : 0.0;
    vec3 color = vec3(0.0);
    if (preview && interior < 1.0) color = topography(position) * (started == 1 ? 0.58 : 1.0);
    float sight = smoothstep(0.15, 0.85, textureLod(groundLOS, gridUV, 0.0).r);
    float alpha = 1.0 - interior * mix(0.58, 1.0, sight);
    color *= (1.0 - interior) / max(alpha, 0.001);
#ifdef WORLD
    fogColor = vec4(color, alpha);
#else
    fogColor = overview != 0 ? vec4(mix(texture(source, uv).rgb, color, alpha), 1.0)
                             : vec4(color, alpha);
#endif
}
