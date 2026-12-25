#version 430 core

layout(location = 0) in vec4 originTime;
layout(location = 1) in vec3 destination;
layout(location = 2) in vec4 lineColor;
uniform mat4 viewProjection;
uniform vec3 animation; // time, inverse lifetime, opacity

out vec4 color;
out vec2 uv;

void main() {
	float age = clamp((animation.x - originTime.w) * animation.y, 0.0, 1.0);
	float width = 5.5 * (1.0 - 0.15 * age);
	vec3 delta = destination - originTime.xyz;
	vec2 normal = vec2(delta.z, -delta.x);
	float squared = dot(normal, normal);
	normal = squared > 0.0 ? normal * inversesqrt(squared) : vec2(1.0, 0.0);
	if (delta.x < 0.0) normal = -normal;

	bool atOrigin = gl_VertexID < 2;
	float side = float(gl_VertexID % 2);
	vec3 pos = atOrigin ? originTime.xyz : destination;
	pos.xz += normal * ((side - 0.5) * width);
	gl_Position = viewProjection * vec4(pos, 1.0);

	// Keep the texture pitch fixed at four initial line widths as the line fades.
	float u = atOrigin ? 1.0 + length(delta) / 22.0 : 0.0;
	uv = vec2(u + fract(animation.x * 2.4), side);
	color = vec4(lineColor.rgb, lineColor.a * animation.z * (1.0 - age));
}
