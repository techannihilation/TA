layout(location = 0) in vec3 position;
layout(location = 1) in vec3 normal;
layout(location = 4) in vec4 uv;
layout(location = 5) in uvec3 bones;
layout(location = 6) in uvec4 definition;
layout(location = 7) in vec4 radar;

out vec2 texCoord;
out vec3 worldNormal;
out vec3 cameraDir;
flat out vec3 tint;
out float fog;

void main() {
	// Static bind pose only. Never read a hidden unit's transform or piece animation.
	uint piece = (bones.x & 255u) | ((bones.z & 255u) << 8u);
	Transform bindPose = GetStaticPieceModelTransform(definition.w, piece);
	vec3 world = radar.xyz + ApplyTransform(bindPose, position);
	worldNormal = RotateByQuaternion(bindPose.quat, normal);
	texCoord = uv.xy;
	tint = teamColor[int(radar.w)].rgb;
	cameraDir = world - cameraViewInv[3].xyz;
	fog = clamp((fogParams.y - length(cameraDir)) * fogParams.w, 0.0, 1.0);
	gl_Position = cameraViewProj * vec4(world, 1.0);
}
