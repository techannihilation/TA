// The widget prepends Recoil's model uniform layout and the GLSL version.
layout(location = 0) in uvec4 instanceData;
layout(location = 1) in vec4 origin;
layout(location = 2) in vec4 destination;
out vec4 color;

const vec4 colors[] = vec4[](
    vec4(0.5, 1.0, 0.5, 0.5),  // move
    vec4(0.5, 0.5, 1.0, 0.5),  // fight
    vec4(0.3, 0.3, 1.0, 0.5),  // patrol
    vec4(1.0, 0.2, 0.2, 0.5),  // attack ground
    vec4(0.5, 0.1, 0.8, 0.9)   // force move
);

void main() {
    vec3 pos = destination.xyz;
    if (gl_VertexID == 0) {
        pos = origin.xyz;
        if (origin.w > 0.0) pos += models[instanceData.y].drawPos.xyz;
    }
    gl_Position = gl_ModelViewProjectionMatrix * vec4(pos, 1.0);
    color = gl_VertexID == 0 ? vec4(0.4, 0.4, 0.4, 0.7) : colors[int(destination.w)];
}
