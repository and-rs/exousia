#version 450

// Default passthrough post-processing shader (zero visual alteration).
// Custom Ghostty/Kitty-style shaders implement this same uniform/sampler ABI.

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
    out_color = texture(iChannel0, v_uv);
}
