#version 430 compatibility
// Each invocation produces at most 20 spark quads or four 5-line crystals.
layout(points, invocations=13) in;
layout(triangle_strip, max_vertices=80) out;
out gl_PerVertex { vec4 gl_Position; };
in vec3 build[];
in float pixels[];
out vec3 uv;
flat out vec4 light;
uniform vec2 halfView;

const float TAU = 6.28318530718;
float random01(float k) { return fract(sin(k * 137.314 + 2.84) * 16384.137); }
vec2 radial(float angle) { return vec2(cos(angle), sin(angle)); }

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
	float size = (2.6 + 3.9 * fract(seed * 356.0)) * p.w;
	for (int c = 0; c < 4; ++c) {
		uv = vec3((c&1)*2-1, (c>>1)*2-1, -1.0);
		light = vec4(seed, 0.0, 0.0, power);
		gl_Position = p + vec4(uv.xy * size / halfView, 0.0, 0.0);
		EmitVertex();
	}
	EndPrimitive();
}

void line(vec4 a, vec4 b, float width, vec4 color) {
	vec2 delta = halfView * (b.xy / b.w - a.xy / a.w);
	float len = length(delta);
	vec2 tangent = len < 0.01 ? vec2(1,0) : delta / len;
	vec2 normal = vec2(-tangent.y, tangent.x);
	for (int c = 0; c < 4; ++c) {
		float side = float((c & 1) * 2 - 1);
		float end = float(c >> 1);
		vec4 p = c < 2 ? a : b;
		p.xy += (tangent * (end * 2.0 - 1.0) + normal * side) * width * p.w / halfView;
		gl_Position = p;
		uv = vec3((len / width + 2.0) * end - 1.0, side, len / width);
		light = color;
		EmitVertex();
	}
	EndPrimitive();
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
	if (pixels[0] <= 40.0) return;
	float mode = floor(build[0].x);
	float t = fract(build[0].x) * 2.0;
	if (t <= 0.0 || t >= 1.0 || (mode != 4.0 && mode != 6.0)) return;
	float fade = smoothstep(40.0, 80.0, pixels[0]);
	float lod = min(pixels[0] / 360.0, 1.0);
	bool nano = mode == 4.0;
	float count = (nano ? 260.0 : 49.0) * lod * lod;
	fade *= nano ? smoothstep(0.0, 0.042, t) * (1.0 - smoothstep(0.94, 1.0, t))
	             : smoothstep(0.0, 0.068, t) * (1.0 - smoothstep(0.84, 0.99, t));
	for (float i = float(gl_InvocationID); i < count; i += 13.0) {
		float power = fade * min(1.0, count - i);
		if (nano) spark(gl_in[0].gl_Position.xyz, t, build[0].y, build[0].z, i, power);
		else crystal(gl_in[0].gl_Position.xyz, t, build[0].y, build[0].z, i, power);
	}
}
