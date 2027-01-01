uniform sampler2D history;
uniform sampler2D source;
uniform vec2 mapSize;
uniform float cellSize;
uniform vec4 startBox;
uniform int overview;
in vec2 uv;
out vec4 fogColor;

#ifdef WORLD
uniform bool afterWater;
uniform sampler2D sceneDepth;
uniform mat4 inverseViewProjection;
uniform mat4 viewProjection;
uniform vec3 eye;
uniform float borderHeight;
#endif

float scoutedFade(vec2 position, ivec2 cell) {
    float coverage = textureLod(history, position / mapSize, 0.0).r;
    if (coverage >= 1.0) return 1.0;
    if (coverage <= 0.5) return 0.0;

    // At a corner with three known cells, bilinear filtering still gives
    // 75% coverage at the tip. Fade to the unknown cell's sides and corner.
    vec2 offset = position / cellSize - (vec2(cell) + 0.5);
    ivec2 other = clamp(cell + ivec2(sign(offset)), ivec2(0), textureSize(history, 0) - 1);
    float acrossX = texelFetch(history, ivec2(other.x, cell.y), 0).r;
    float acrossZ = texelFetch(history, ivec2(cell.x, other.y), 0).r;
    float diagonal = texelFetch(history, other, 0).r;
    if (acrossX + acrossZ + diagonal == 2.0) {
        vec2 edge = 0.5 - abs(offset);
        if (acrossX == 0.0) edge.y = 0.0;
        if (acrossZ == 0.0) edge.x = 0.0;
        coverage = 0.5 + length(edge);
    }
    return smoothstep(0.50, 0.99, coverage);
}

void main() {
#ifdef WORLD
    ivec2 pixel = ivec2(uv * vec2(textureSize(source, 0)));
    float depth = texelFetch(source, pixel, 0).r;
#if CLIP_ZERO_TO_ONE
    float z = depth;
#else
    float z = depth * 2.0 - 1.0;
#endif
    vec4 projected = inverseViewProjection * vec4(uv * 2.0 - 1.0, z, 1.0);
    vec3 ground = projected.xyz / projected.w;
    bool sky = depth >= 1.0;
    if (afterWater) {
        float scene = texelFetch(sceneDepth, pixel, 0).r;
        bool underwater = !sky && ground.y < 0.0 && eye.y > 0.0;
        if (underwater) {
            vec3 ray = ground - eye;
            vec2 plane = eye.xz + ray.xz * (-eye.y / min(ray.y, -0.001));
            ground = vec3(plane.x, 0.0, plane.y);
            vec4 water = viewProjection * vec4(ground, 1.0);
            float surface = water.z / water.w;
#if !CLIP_ZERO_TO_ONE
            surface = surface * 0.5 + 0.5;
#endif
            depth = min(depth, surface);
        }
        // Refractive water can write its own depth. Only models in front
        // of the surface (including aircraft over unexplored ground) bypass fog.
        float slope = fwidth(depth);
        if (scene < depth - (underwater ? slope + 0.0000002 : 0.0)) discard;
    }
    vec2 position = ground.xz;
#else
    vec2 position = uv * mapSize;
#endif
    ivec2 cell = clamp(ivec2(floor(position / cellSize)), ivec2(0), textureSize(history, 0) - 1);
    bool inBox = all(greaterThanEqual(position, startBox.xy)) && all(lessThan(position, startBox.zw));
    bool known = texelFetch(history, cell, 0).r > 0.5;
#ifdef WORLD
    if (sky || any(lessThan(position, vec2(0.0))) || any(greaterThan(position, mapSize))) {
        // Fill the gap between a lower terrain edge and the level outline with fog.
        vec3 ray = ground - eye;
        float dy = eye.y - borderHeight;
        vec2 onPlane = eye.xz * (-ray.y) + ray.xz * dy;
        bool inside = dy > 0.0 && all(greaterThanEqual(onPlane, vec2(0.0)))
            && all(lessThanEqual(onPlane, mapSize * (-ray.y)));
        fogColor = inside ? vec4(0.0, 0.0, 0.0, 1.0) : vec4(0.052, 0.073, 0.098, 1.0);
        return;
    }
    if (!known && !inBox) {
        fogColor = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }
#endif
    // Use the same terrain and inward fade for the start rectangle and
    // previously scouted ground. Never blend terrain beyond the known area.
    float interior = known ? scoutedFade(position, cell) : 0.0;
    if (inBox) {
        vec2 lower = mix(position - startBox.xy, vec2(cellSize), lessThanEqual(startBox.xy, vec2(0.0)));
        vec2 upper = mix(startBox.zw - position, vec2(cellSize), greaterThanEqual(startBox.zw, mapSize));
        vec2 distanceToEdge = min(lower, upper);
        float boxFade = smoothstep(0.0, 0.5 * cellSize, min(distanceToEdge.x, distanceToEdge.y));
        interior = max(interior, boxFade);
    }
#ifndef WORLD
    if (overview != 0) {
        fogColor = vec4(texture(source, uv).rgb * interior, 1.0);
        return;
    }
#endif
    fogColor = vec4(0.0, 0.0, 0.0, 1.0 - interior);
}
