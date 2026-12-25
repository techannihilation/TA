#version 430 core

layout(binding = 0) uniform sampler2D lineTexture;
in vec4 color;
in vec2 uv;
out vec4 fragColor;

void main() {
	fragColor = color * texture(lineTexture, uv);
}
