layout(early_fragment_tests) in;
layout(binding = 0) uniform sampler2D diffuseTex;
layout(binding = 1) uniform sampler2D materialTex;
layout(binding = 2) uniform sampler2DShadow shadowTex;
uniform vec2 drawParams; // opacity, shadows enabled

in vec2 texCoord;
in vec3 worldNormal;
in vec3 cameraDir;
flat in vec3 tint;
in float fog;
out vec4 color;

void main() {
	vec4 material = texture(materialTex, texCoord);
	float alpha = drawParams.x * material.a;
	if (alpha <= 0.1) discard;

	vec4 diffuse = texture(diffuseTex, texCoord);
	vec3 normal = normalize(worldNormal);
	float incidence = max(dot(normal, sunDir.xyz), 0.001);
	float sunlight = 1.0;
	if (drawParams.y > 0.0) {
		vec3 world = cameraDir + cameraViewInv[3].xyz;
		vec3 coord = (shadowView * vec4(world, 1.0)).xyz;
		coord.xy += vec2(0.5);
		float shadow = min(texture(shadowTex, coord), smoothstep(0.0, 0.35, incidence));
		sunlight = mix(1.0, shadow, shadowDensity.y);
	}
	vec3 light = sunAmbientModel.rgb + sunDiffuseModel.rgb * (incidence * sunlight);
	vec3 shaded = mix(diffuse.rgb, tint, diffuse.a) * (light + material.r);
	color = vec4(mix(fogColor.rgb, shaded, fog), alpha);
}
