#version 430 compatibility
// Each invocation emits at most 20 quads (80 vertices).
layout(points, invocations=13) in;
layout(triangle_strip, max_vertices=80) out;
out gl_PerVertex { vec4 gl_Position; };
in vec4 build[];
in float particleScale[];
out vec3 uv;
flat out vec4 light;
uniform vec2 halfView;

const float TAU = 6.28318530718;
float random01(float k) { return fract(sin(k * 137.314 + 2.84) * 16384.137); }
vec2 radial(float angle) { return vec2(cos(angle), sin(angle)); }

// Negative light alpha selects the storm profile for both sprites and lines.
void billboard(vec4 center, float size, vec4 color) {
	if (center.w <= 0.0) return;
	for (int c = 0; c < 4; ++c) {
		uv = vec3((c&1)*2-1, (c>>1)*2-1, -1.0);
		light = color;
		gl_Position = center + vec4(uv.xy * size * center.w / halfView, 0.0, 0.0);
		EmitVertex();
	}
	EndPrimitive();
}

void spark(vec3 origin, float t, float height, float radius, float i, float fade) {
	// Seed each orbit once per approach so particles converge continuously
	// at the same rising plane as the green nano material.
	float cycle = t * 7.0 + random01(i);
	float k = i + floor(cycle) * 269.0;
	float f = 1.0 - fract(cycle);
	float seed = random01(k + 7.0);
	float angle = seed * TAU;
	float scale = min(1.0, radius / 80.0);
	vec2 at = radial(angle) * radius * sqrt(random01(k + 19.0));
	at += radial(angle + f * 2.7) * (9.0 + 43.0 * random01(k + 31.0)) * scale * f;
	float y = t * (height + 14.0) - 9.0 * seed + f * (22.0 + 39.0 * random01(k + 48.0)) * scale;
	vec4 p = gl_ModelViewProjectionMatrix * vec4(origin + vec3(at.x, y, at.y), 1.0);
	float power = fade * (1.0 - smoothstep(0.48, 1.0, f)) * smoothstep(0.0, 0.17, f);
	float size = (2.6 + 3.9 * fract(seed * 356.0)) * particleScale[0];
	billboard(p, size, vec4(seed, 0.0, 0.0, power));
}

void line(vec4 a, vec4 b, float baseWidth, vec4 color) {
	if (min(a.w, b.w) <= 0.0) return;
	float width = baseWidth * particleScale[0];
	// Storm segments meet end to end. Only crystal strokes need rounded caps.
	float cap = color.a < 0.0 ? 0.035 : 1.0;
	vec2 delta = halfView * (b.xy / b.w - a.xy / a.w);
	float len = length(delta);
	vec2 tangent = len < 0.01 ? vec2(1,0) : delta / len;
	vec2 normal = vec2(-tangent.y, tangent.x);
	for (int c = 0; c < 4; ++c) {
		float side = float((c & 1) * 2 - 1);
		float end = float(c >> 1);
		vec4 p = c < 2 ? a : b;
		p.xy += (tangent * ((end * 2.0 - 1.0) * cap) + normal * side) * width * p.w / halfView;
		gl_Position = p;
		uv = vec3((len / width + 2.0 * cap) * end - cap, side, len / width);
		light = color;
		EmitVertex();
	}
	EndPrimitive();
}

// ARM. Keep the same path endpoints at every zoom level. The noise changes
// with simulation time, while construction progress controls the strike height.
vec3 stormNoise(float key) {
	vec3 v = fract(key * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yxz + 33.33);
	return fract((v.xxy + v.yzz) * v.zyx) - 0.5;
}

vec3 stormPoint(vec3 a, vec3 b, float seed, float u, float phase, float spread) {
	float k = seed + u * 137.1;
	float frame = mod(floor(phase), 256.0);
	vec3 jitter = mix(stormNoise(k + frame), stormNoise(k + mod(frame + 1.0, 256.0)),
	                  smoothstep(0.0, 1.0, fract(phase)));
	vec3 axis = normalize(b - a);
	vec3 v = normalize(cross(axis, vec3(0, 0, 1)));
	vec3 w = cross(axis, v);
	float fork = 0.41 * sin(u * 13.0 + phase * 0.26 + seed) + 0.23 * sin(u * 28.0 + phase * 0.57);
	float width = min(spread, 0.25 * length(b - a)) * sin(3.141593 * u);
	return mix(a, b, u) + width * (v * (fork + 0.59 * jitter.x)
	                              + w * (0.29 * cos(11.0 * u + seed) + 0.50 * jitter.z));
}

vec4 stormProject(vec3 offset) {
	return gl_ModelViewProjectionMatrix * vec4(gl_in[0].gl_Position.xyz + offset, 1.0);
}

void stormBolt(vec3 a, vec3 b, float seed, float phase, float spread, float start,
               float span, int count, float width, vec3 energy, bool taper) {
	vec4 prev = stormProject(stormPoint(a, b, seed, start, phase, spread));
	for (int i = 1; i <= count; ++i) {
		float u = start + span * float(i) / float(count);
		vec4 next = stormProject(stormPoint(a, b, seed, u, phase, spread));
		line(prev, next, width, vec4(energy * (taper ? 1.0 - u : 1.0), -1.0));
		prev = next;
	}
}

void storm(float t, float height, float radius) {
	float scale = particleScale[0];
	if (scale <= 0.085) return;
	float fade = smoothstep(0.085, 0.34, scale) * smoothstep(0.0, 0.065, t)
	           * (1.0 - smoothstep(0.88, 1.0, t));
	int detail = scale > 0.60 ? 4 : (scale > 0.28 ? 2 : 1);
	float pixels = halfView.y / 480.0;
	float time = build[0].w / 6.0;
	float level = clamp(1.36 * t - 0.18, 0.04, 1.0);
	float reach = radius * (0.34 + 0.31 * sin(3.141593 * level));
	vec3 arc = vec3(0.24, 0.38, 1.0) * fade;

	// Eight half-bolts, three pairs of forks and two sets of contact sparks.
	int id = gl_InvocationID;
	bool forks = id >= 8 && id <= 10;
	for (int j = 0; j < (forks ? 2 : 1); ++j) {
		float side = ((forks ? j : id) & 1) == 0 ? 1.0 : -1.0;
		float phase = time * 25.0 + side * 0.75;
		float power = 0.74 + 0.19 * sin(time * 34.0 + side) + 0.07 * sin(time * 58.0);
		vec3 hit = vec3(side * reach, level * height, radius * (0.1 + 0.18 * sin(time * 16.0)));
		vec3 pole = vec3(side * radius * 1.62, 0.88, radius * (0.17 * side + 0.11));
		vec3 sky = vec3(side * radius * 1.24, height + max(0.55 * height, radius), -0.56 * radius);
		if (id < 8) {
			bool upper = id < 4;
			float start = (id & 2) == 0 ? 0.0 : 0.5;
			stormBolt(upper ? sky : pole, hit, (upper ? 21.0 : 170.0) + side * 19.0, phase,
			          radius * (upper ? 0.39 : 0.31), start, 0.5, 4 * detail,
			          pixels * (upper ? 15.0 : 11.0), arc * power * (upper ? 2.16 : 1.55), false);
		} else if (forks) {
			if (detail == 1) return;
			float n = float(id - 8);
			vec3 head = stormPoint(sky, hit, 21.0 + side * 19.0, 0.5 + n * 0.1875, phase, 0.39 * radius);
			vec3 tail = head + vec3(side * (0.63 - 0.60 * n), -0.47, 0.33) * radius;
			stormBolt(head, tail, 67.0 + n, phase, 0.21 * radius, 0.0, 1.0,
			          5 * detail / 2, pixels * 5.2, arc * power, true);
		} else {
			vec4 flare = vec4(arc * power * 2.38, -1.0);
			billboard(stormProject(pole), 78.0 * pixels * scale, flare);
			billboard(stormProject(hit), 98.0 * pixels * scale, flare);
			for (int i = 0; i < 4 * detail; ++i) {
				float k = float(2 * i + id);
				float age = fract(time * 7.0 + random01(k));
				vec3 dir = normalize(stormNoise(k + 28.0));
				vec3 p = hit + dir * (age * 0.54 * radius);
				vec3 sparkColor = vec3(0.47, 0.74, 1.0) * fade * (1.0 - age);
				line(stormProject(p), stormProject(p + dir * 0.092 * radius), 4.2 * pixels, vec4(sparkColor, -1.0));
			}
		}
	}
}

void crystal(vec3 origin, float t, float height, float radius, float i, float fade) {
	float dt = fract(t * 3.1 + random01(i));
	float r = random01(i + 390.0);
	vec2 at = radial(random01(i + 24.0) * TAU) * (0.69 + 0.52 * r) * (1.0 - 0.24 * t);
	vec3 center = origin + radius * vec3(at.x, -0.066 + 0.37 * dt, at.y);
	center.y += t * height;
	float pulse = sin(dt * 3.14159265);
	float size = radius * (0.012 + 0.033 * r) * pulse;
	vec4 p = gl_ModelViewProjectionMatrix * vec4(center, 1.0);
	vec4 dx = gl_ModelViewProjectionMatrix[0] * size;
	vec4 dy = (0.18 * gl_ModelViewProjectionMatrix[0] + gl_ModelViewProjectionMatrix[1]) * size;
	vec4 top = p + dy * 2.7, bottom = p - dy * 1.93;
	vec4 color = vec4(mix(vec3(0.64,0.145,0.016), vec3(1.0,0.41,0.054), r), 0.86 * pulse * fade);
	line(top, p-dx, 2.0, color);
	line(p-dx, bottom, 2.0, color);
	line(bottom, p+dx, 2.0, color);
	line(p+dx, top, 2.0, color);
	line(top, bottom, 3.5, color);
}

void main() {
	if (particleScale[0] <= 0.0) return;
	float mode = floor(build[0].x);
	float t = fract(build[0].x) * 2.0;
	if (t <= 0.0 || t >= 1.0) return;
	if (mode == 1.0) {
		storm(t, build[0].y, build[0].z);
		return;
	}
	if (mode != 4.0 && mode != 6.0) return;
	bool nano = mode == 4.0;
	int count = nano ? 260 : 49;
	float fade = nano ? smoothstep(0.0, 0.042, t) * (1.0 - smoothstep(0.94, 1.0, t))
	             : smoothstep(0.0, 0.068, t) * (1.0 - smoothstep(0.84, 0.99, t));
	for (int i = gl_InvocationID; i < count; i += 13) {
		if (nano) spark(gl_in[0].gl_Position.xyz, t, build[0].y, build[0].z, float(i), fade);
		else crystal(gl_in[0].gl_Position.xyz, t, build[0].y, build[0].z, float(i), fade);
	}
}
