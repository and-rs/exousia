#version 450

// Built-in Ghostty/Kitty-style post-processing shader: subtle CRT scanlines,
// soft phosphor bloom, gentle vignette, and faint cursor halo.
// Enable with: ./build/exousia --crt  (or --shader shaders/compiled/post_crt.frag.spv)

layout(set = 2, binding = 0) uniform sampler2D iChannel0;

layout(std140, set = 3, binding = 0) uniform PostUniforms {
    vec4 iResolution; // xy = viewport px, zw = cell size px
    vec4 iTime;       // x = elapsed s, y = delta s, z = frame count, w = 0
    vec4 iCursor;     // xy = cursor pixel pos, zw = cursor pixel size
    vec4 iBgColor;    // rgb = default background, a = 1
};

layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 out_color;

void main() {
    vec2 texel = 1.0 / max(iResolution.xy, vec2(1.0));
    vec3 base = texture(iChannel0, v_uv).rgb;

    // 4-tap phosphor bloom around bright glyphs.
    vec3 blur = 0.25 * (
        texture(iChannel0, v_uv + vec2( texel.x,  texel.y) * 1.5).rgb +
        texture(iChannel0, v_uv + vec2(-texel.x,  texel.y) * 1.5).rgb +
        texture(iChannel0, v_uv + vec2( texel.x, -texel.y) * 1.5).rgb +
        texture(iChannel0, v_uv + vec2(-texel.x, -texel.y) * 1.5).rgb
    );
    vec3 col = base + max(blur - iBgColor.rgb, vec3(0.0)) * 0.22;

    // Subtle scanlines modulated by pixel Y.
    float scan = 0.94 + 0.06 * sin(v_uv.y * iResolution.y * 3.14159265);
    col *= scan;

    // Gentle radial vignette.
    vec2 centered = v_uv * 2.0 - 1.0;
    float vig = clamp(1.0 - dot(centered, centered) * 0.14, 0.78, 1.0);
    col *= vig;

    // Soft ambient cursor glow when cursor is visible (iCursor.z > 0).
    if (iCursor.z > 0.0) {
        vec2 px = v_uv * iResolution.xy;
        vec2 c_center = iCursor.xy + iCursor.zw * 0.5;
        float dist = length((px - c_center) / max(iResolution.zw, vec2(1.0)));
        float glow = exp(-dist * 1.4) * (0.06 + 0.02 * sin(iTime.x * 4.0));
        col += vec3(glow);
    }

    out_color = vec4(clamp(col, 0.0, 1.0), 1.0);
}
