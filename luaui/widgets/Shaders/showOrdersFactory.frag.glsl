#version 430 core
layout(binding = 0) uniform sampler2D atlas;
in vec2 uv;
out vec4 fragColor;

void main() {
    fragColor = texture(atlas, uv);
}
