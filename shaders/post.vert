#version 450

// Fullscreen triangle vertex shader for post-processing passes over the grid.
// Requires no vertex buffer; generates a single screen-covering triangle.

layout(location = 0) out vec2 v_uv;

void main() {
    vec2 pos = vec2((gl_VertexIndex == 1) ? 3.0 : -1.0,
                    (gl_VertexIndex == 2) ? -3.0 : 1.0);
    gl_Position = vec4(pos, 0.0, 1.0);
    v_uv = vec2((pos.x + 1.0) * 0.5, (1.0 - pos.y) * 0.5);
}
