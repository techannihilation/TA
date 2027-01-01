#version 420 core

noperspective in float distancePx;
flat in vec4 ends;
out vec4 color;

void main() {
    float d = distancePx;
    float cornerPx = min(length(gl_FragCoord.xy - ends.xy), length(gl_FragCoord.xy - ends.zw));
    float corner = 1.0 - smoothstep(27.0, 29.0, cornerPx);
    float line = 0.86 * (1.0 - smoothstep(0.09, 1.39, abs(d)));
    line += 0.65 * corner * (1.0 - smoothstep(0.65, 1.95, abs(d - 0.6)));
    vec3 glow = vec3(0.070, 0.101, 0.130) * exp(-max(d, 0.0) / 58.0);
    float outside = smoothstep(-0.55, 0.55, d);
    vec3 background = vec3(0.052, 0.073, 0.098) + glow * (1.0 - smoothstep(116.0, 160.0, d));
    color = vec4(vec3(line) + outside * background, min(1.0, max(outside, line)));
}
