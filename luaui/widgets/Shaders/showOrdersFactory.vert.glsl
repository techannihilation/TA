// The widget prepends Recoil's model uniform layout and the GLSL version.
layout(location = 0) in uvec4 instanceData;
layout(location = 1) in vec3 cell; // grid column, row, zero-based atlas index
uniform mat4 viewProjection;
uniform vec2 viewport;
uniform vec3 layoutPx; // grid pitch, tile size, atlas columns
out vec2 uv;

void main() {
    vec4 anchor = viewProjection * vec4(models[instanceData.y].drawPos.xyz, 1.0);
    if (anchor.w <= 0.0) {
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        return;
    }
    vec2 corner = vec2(gl_VertexID & 1, gl_VertexID >> 1);
    vec2 base = round((anchor.xy / anchor.w * 0.5 + 0.5) * viewport);
    vec2 offset = cell.xy * layoutPx.x + corner * layoutPx.y;
    vec2 pixel = base + offset * vec2(1.0, -1.0);
    gl_Position = vec4(pixel * (2.0 / viewport) - 1.0, 0.0, 1.0);
    vec2 tile = vec2(mod(cell.z, layoutPx.z), floor(cell.z / layoutPx.z));
    uv = (tile + vec2(corner.x, 1.0 - corner.y)) / layoutPx.z;
}
