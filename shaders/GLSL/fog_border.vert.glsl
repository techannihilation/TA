#version 420 core

uniform mat4 viewProjection;
uniform vec4 viewport;
uniform vec2 mapSize;
uniform float borderHeight;

noperspective out float distancePx;
flat out vec4 ends;

const vec2 corners[4] = vec2[4](vec2(0,0), vec2(1,0), vec2(1,1), vec2(0,1));

vec4 project(int i) {
    vec2 pos = corners[i & 3] * mapSize;
    return viewProjection * vec4(pos.x, borderHeight, pos.y, 1.0);
}

// Outward screen normal for a clockwise edge, including near-plane crossings.
vec2 normalAt(vec4 a, vec4 b) {
    vec2 v = (b.xy * a.w - a.xy * b.w) * viewport.xy;
    return vec2(-v.y, v.x) / max(length(v), 1e-6);
}

vec2 pixel(vec4 p) {
    return p.w > 0.0 ? (p.xy / p.w + 1.0) * viewport.xy * 0.5 + viewport.zw : vec2(1e8);
}

void main() {
    // Two vertices per corner, repeating the first pair to close the strip.
    int i = gl_VertexID >> 1;
    vec4 prev = project(i + 3);
    vec4 p = project(i);
    vec2 a = normalAt(prev, p);
    vec2 b = normalAt(p, project(i + 1));
    vec2 offset = (a + b) / max(0.25, 1.0 + dot(a, b));
    ends = vec4(pixel(prev), pixel(p));
    distancePx = (gl_VertexID & 1) == 0 ? -3.0 : 160.0;
    p.xy += offset * (2.0 * distancePx / viewport.xy) * p.w;
    gl_Position = p;
}
