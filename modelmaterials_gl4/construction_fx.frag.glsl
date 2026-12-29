#version 430 compatibility
in vec3 uv;
flat in vec4 light;
out vec4 fragColor;
void main() {
	vec3 radiance;
	if (light.a < 0.0) {
		// ARM storm. The geometry shader has already applied the distance and build fades.
		if (uv.z < 0.0) {
			vec2 a = abs(uv.xy);
			float d2 = dot(a, a);
			float ray = exp2(-3.6 * a.x - 123.0 * a.y) + 0.4 * exp2(-16.0 * a.y - 125.0 * a.x);
			radiance = light.rgb * (0.23 * exp2(-6.2 * d2) + 0.7 * exp2(-45.0 * d2)
			                      + 2.2 * exp2(-365.0 * d2) + 0.9 * ray);
		} else {
			float beyond = max(0.0, max(-uv.x, uv.x - uv.z));
			float d2 = uv.y * uv.y + 2.0 * beyond * beyond;
			radiance = light.rgb * (0.36 * exp2(-6.0 * d2) + 1.16 * exp2(-100.0 * d2));
		}
		fragColor = vec4(radiance, 0.0);
		return;
	}
	if (uv.z < 0.0) {
		float halo = exp2(-dot(uv.xy, uv.xy) * 5.5);
		float core = 1.0 - smoothstep(0.12, 0.28, max(abs(uv.x), abs(uv.y)));
		vec3 green = mix(vec3(0.015,0.94,0.18), vec3(0.39,1.0,0.04), light.x);
		radiance = green * (core + 0.24 * halo) + vec3(0.38,0.6,0.35) * core * light.x;
	} else {
		float d = length(vec2(uv.x - clamp(uv.x, 0.0, uv.z), uv.y));
		float glow = exp2(-6.5 * d * d);
		float inner = 1.0 - smoothstep(0.055, 0.245, d);
		float fade = uv.z < 0.5 ? 1.0 : 1.0 - smoothstep(0.0, 0.35, max(-uv.x, uv.x - uv.z));
		radiance = (light.rgb * (0.42 * glow + inner) + vec3(0.64,0.215,0.052) * inner * inner) * fade;
	}
	fragColor = vec4(radiance * light.a, 0.0);
}
