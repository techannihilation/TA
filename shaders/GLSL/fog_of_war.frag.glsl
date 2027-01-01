uniform sampler2D history;
uniform sampler2D groundLOS;
uniform sampler2D source;
uniform vec2 mapSize;
uniform float cellSize;
uniform vec4 startBox;
uniform int overview;
in vec2 uv;
out vec4 fogColor;

#ifdef WORLD
uniform sampler2D sceneDepth;
uniform mat4 inverseViewProjection;
uniform mat4 viewProjection;
uniform vec3 eye;
#endif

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
    bool inBox = all(greaterThanEqual(position, startBox.xy)) && all(lessThan(position, startBox.zw));
    bool known = texelFetch(history, cell, 0).r > 0.5;
#ifdef WORLD
    // Hide the elevation-dependent silhouette at the edges of an unknown
    // map. Only its rectangular footprint at sea level should be visible.
    vec2 edge = min(plane, mapSize - plane) / max(fwidth(plane), vec2(0.001));
    float border = min(edge.x, edge.y);
    if (foreground) discard;
    if (sky || (!known && !inBox)) {
        vec3 outside = vec3(0.026, 0.041, 0.055);
        vec3 color = mix(outside, vec3(0.0), smoothstep(-1.0, 0.0, border));
        if (ray.y < 0.0) color += (1.0 - smoothstep(0.0, 1.4, abs(border))) * vec3(0.28, 0.38, 0.41);
        fogColor = vec4(color, 1.0);
        return;
    }
#endif
    // Use the same terrain and inward fade for the start rectangle and
    // previously scouted ground. Never blend terrain beyond the known area.
    float interior = known ? smoothstep(0.50, 0.99, textureLod(history, gridUV, 0.0).r) : 0.0;
    if (inBox) {
        vec2 lower = mix(position - startBox.xy, vec2(cellSize), lessThanEqual(startBox.xy, vec2(0.0)));
        vec2 upper = mix(startBox.zw - position, vec2(cellSize), greaterThanEqual(startBox.zw, mapSize));
        vec2 distanceToEdge = min(lower, upper);
        float boxFade = smoothstep(0.0, 0.5 * cellSize, min(distanceToEdge.x, distanceToEdge.y));
        interior = max(interior, boxFade);
    }
    float sight = smoothstep(0.15, 0.85, textureLod(groundLOS, gridUV, 0.0).r);
    float light = interior * mix(0.58, 1.0, sight);
#ifndef WORLD
    if (overview != 0) {
        fogColor = vec4(texture(source, uv).rgb * light, 1.0);
        return;
    }
#endif
    fogColor = vec4(0.0, 0.0, 0.0, 1.0 - light);
}
