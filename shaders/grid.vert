#version 450

// Instanced terminal grid vertex shader for SDL3 GPU (SPIR-V).
// SDL3 GPU vertex resource layout:
//   set = 0: storage buffers (binding 0 = CellInstance[])
//   set = 1: uniform buffers (binding 0 = GridUniforms)

struct CellInstance {
    vec4 rect;       // x, y, w, h in pixels
    vec4 uv;         // u0, v0, u1, v1 in glyph atlas (0..1)
    vec4 fg_color;   // r, g, b, a
    vec4 bg_color;   // r, g, b, a
    vec4 glyph_rect; // gx, gy, gw, gh relative to cell origin (pixels)
    vec4 flags;      // x = style bits, y = cursor kind, z = cursor alpha, w = reserved
};

layout(std140, set = 0, binding = 0) readonly buffer CellBuffer {
    CellInstance cells[];
};

layout(std140, set = 1, binding = 0) uniform GridUniforms {
    vec4 resolution;   // xy = viewport px, zw = cell size px
    vec4 cursor_color; // rgb = cursor color, a = 1
};

layout(location = 0) out vec2 v_local_px;
layout(location = 1) out vec2 v_cell_size;
layout(location = 2) out vec4 v_glyph_rect;
layout(location = 3) out vec4 v_atlas_uv;
layout(location = 4) out vec4 v_fg;
layout(location = 5) out vec4 v_bg;
layout(location = 6) out vec4 v_flags;
layout(location = 7) out vec4 v_cursor_color;

const vec2 QUAD_CORNERS[6] = vec2[6](
    vec2(0.0, 0.0),
    vec2(1.0, 0.0),
    vec2(1.0, 1.0),
    vec2(0.0, 0.0),
    vec2(1.0, 1.0),
    vec2(0.0, 1.0)
);

void main() {
    CellInstance c = cells[gl_InstanceIndex];
    vec2 corner = QUAD_CORNERS[gl_VertexIndex];
    vec2 local_px = corner * c.rect.zw;
    vec2 px = c.rect.xy + local_px;

    vec2 ndc;
    ndc.x = (px.x / resolution.x) * 2.0 - 1.0;
    ndc.y = 1.0 - (px.y / resolution.y) * 2.0;

    gl_Position = vec4(ndc, 0.0, 1.0);
    v_local_px = local_px;
    v_cell_size = c.rect.zw;
    v_glyph_rect = c.glyph_rect;
    v_atlas_uv = c.uv;
    v_fg = c.fg_color;
    v_bg = c.bg_color;
    v_flags = c.flags;
    v_cursor_color = cursor_color;
}
