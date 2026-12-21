#version 450

// Instanced terminal grid fragment shader for SDL3 GPU (SPIR-V).
// SDL3 GPU fragment resource layout:
//   set = 2: sampled textures (binding 0 = glyph atlas)

layout(set = 2, binding = 0) uniform sampler2D u_atlas;

layout(location = 0) in vec2 v_local_px;
layout(location = 1) in vec2 v_cell_size;
layout(location = 2) in vec4 v_glyph_rect;
layout(location = 3) in vec4 v_atlas_uv;
layout(location = 4) in vec4 v_fg;
layout(location = 5) in vec4 v_bg;
layout(location = 6) in vec4 v_flags;
layout(location = 7) in vec4 v_cursor_color;

layout(location = 0) out vec4 out_color;

void main() {
    vec3 col = v_bg.rgb;
    uint style_bits = uint(v_flags.x + 0.5);
    bool is_faint = (style_bits & 8u) != 0u;
    bool is_underline = (style_bits & 1u) != 0u;
    bool is_strike = (style_bits & 2u) != 0u;

    vec3 fg = v_fg.rgb;
    float fg_alpha_scale = is_faint ? 0.6 : 1.0;

    // Sample glyph atlas if fragment falls within the cell's glyph bounding box.
    if (v_glyph_rect.z > 0.0 && v_glyph_rect.w > 0.0 && v_atlas_uv.z > v_atlas_uv.x) {
        vec2 rel = (v_local_px - v_glyph_rect.xy) / v_glyph_rect.zw;
        if (rel.x >= 0.0 && rel.x <= 1.0 && rel.y >= 0.0 && rel.y <= 1.0) {
            vec2 uv = mix(v_atlas_uv.xy, v_atlas_uv.zw, rel);
            float cov = texture(u_atlas, uv).a * fg_alpha_scale;
            col = mix(col, fg, cov);
        }
    }

    // Underline & strikethrough decorations.
    if (is_underline && v_local_px.y >= v_cell_size.y - 2.0 && v_local_px.y < v_cell_size.y) {
        col = mix(col, fg, fg_alpha_scale);
    }
    if (is_strike) {
        float mid = floor(v_cell_size.y * 0.52);
        if (v_local_px.y >= mid && v_local_px.y < mid + 1.5) {
            col = mix(col, fg, fg_alpha_scale);
        }
    }

    // Cursor overlay: 1 = block, 2 = bar, 3 = underline, 4 = hollow block.
    int cursor_kind = int(v_flags.y + 0.5);
    if (cursor_kind == 1) {
        col = mix(col, v_cursor_color.rgb, v_flags.z);
    } else if (cursor_kind == 2) {
        if (v_local_px.x < 2.0) {
            col = v_cursor_color.rgb;
        }
    } else if (cursor_kind == 3) {
        if (v_local_px.y >= v_cell_size.y - 2.0) {
            col = v_cursor_color.rgb;
        }
    } else if (cursor_kind == 4) {
        bool edge = v_local_px.x < 1.5 || v_local_px.x >= v_cell_size.x - 1.5 ||
                    v_local_px.y < 1.5 || v_local_px.y >= v_cell_size.y - 1.5;
        if (edge) {
            col = v_cursor_color.rgb;
        }
    }

    out_color = vec4(col, 1.0);
}
