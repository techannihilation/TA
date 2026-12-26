// Recoil supplies the camera and viewport through its uniform buffers.
#ifdef ENERGY_GLOW
layout(location = 3) in float lightMult;
uniform vec4 energyParams; // seconds, brightness, radius multiplier, depth-only mode
#else
layout(location = 0) in vec4 positionRadius;
layout(location = 1) in vec4 colorGlow;
#endif
#ifdef BEAM
layout(location = 2) in vec3 beamVector;
flat out vec4 segment;
#endif

out vec2 uv;
flat out vec4 tint;

#ifndef GLOW
flat out vec4 light;
#endif

void main() {
#ifdef ENERGY_GLOW
    vec2 quad = corner * 0.5 + 0.5;
#else
    vec2 quad = vec2(gl_VertexID & 1, gl_VertexID >> 1);
#endif
#ifdef GLOW
    // Reuse the point instances. Non-cannon lights have zero billboard area.
    float size = colorGlow.w * 0.44;
    vec4 center = cameraView * vec4(positionRadius.xyz, 1.0);
    center.xy += (quad - 0.5) * size;
    gl_Position = cameraProj * center;
    uv = vec2(quad.x, 1.0 - quad.y);
    float peak = max(max(colorGlow.r, colorGlow.g), colorGlow.b);
    tint = vec4(colorGlow.rgb / max(peak, 1e-8), 0.015 + size / 4000.0);
#else
#ifdef ENERGY_GLOW
    float pulse;
    vec3 emitter = emitterPosition(pulse, energyParams.x);
    // The light must reach the ground even for small emitters on tall reactors.
    float radius = 44.0 + max(offsetSize.w * 7.7, abs(offsetSize.y) * 3.0);
    light = vec4(emitter, radius * (0.93 * energyParams.z));
    tint = vec4(tintPiece.rgb * (0.43 * lightMult * energyParams.y * (1.0 + 0.18 * pulse)), 1.0);
#else
    light = positionRadius;
    tint = vec4(colorGlow.rgb, 1.0);
#endif
    // All pixels in a light share these reciprocals.
    tint.w = 1.0 / max(light.w, 1e-8);
    vec3 center = light.xyz;
    float extent = 1.5 * light.w;
#ifdef BEAM
    // Keep the original bounds and the raised endpoint used by TechA lasers.
    center += 0.5 * beamVector;
    extent = 2.0 * light.w + length(beamVector);
    segment.xyz = beamVector + vec3(0.0, 24.0, 0.0);
    segment.w = 1.0 / max(dot(segment.xyz, segment.xyz), 1e-8);
#endif
    vec4 clip = cameraViewProj * vec4(center, 1.0);
    vec2 ndc = clip.xy / max(clip.w, 1e-5);
    float dist = max(distance(center, cameraViewInv[3].xyz), 1e-5);
    vec2 halfSize = (extent / dist) * vec2(viewGeometry.y / viewGeometry.x, 1.0);
    vec2 lo = ndc - halfSize;
    vec2 hi = ndc + halfSize;
#ifdef BEAM
    // Falloff reaches zero at 0.7 radii. Bound the projected capsule with
    // its two endpoint spheres, avoiding a large square around long beams.
    float r = light.w * 0.7;
    vec4 a = cameraViewProj * vec4(light.xyz, 1.0);
    vec4 b = cameraViewProj * vec4(light.xyz + segment.xyz, 1.0);
    if (min(a.w, b.w) > r) {
        vec2 focal = abs(vec2(cameraProj[0][0], cameraProj[1][1]));
        vec2 p = a.xy / a.w;
        vec2 q = b.xy / b.w;
        vec2 dp = r * (focal + abs(p)) / (a.w - r);
        vec2 dq = r * (focal + abs(q)) / (b.w - r);
        lo = max(lo, min(p - dp, q - dq));
        hi = min(hi, max(p + dp, q + dq));
    }
#endif
    vec2 xy = clamp(mix(lo, max(lo, hi), quad), -1.0, 1.0);
    gl_Position = vec4(xy, 0.0, 1.0);
    uv = xy * 0.5 + 0.5;
#endif
}
