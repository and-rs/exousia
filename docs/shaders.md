# Shaders

Exousia uses a two-pass **SDL3 GPU (`SDL_GPUDevice`)** SPIR-V pipeline so custom
post-processing shaders can run directly over the rendered terminal grid.

## Pipeline Overview

1. **Pass 1 — Instanced Grid (`src/shaders/grid.vert`, `src/shaders/grid.frag`)**
   - Uploads a flat `CellInstance[]` storage buffer (`96` bytes/cell, 16-byte aligned)
     and a `1024×1024` RGBA8 glyph atlas rasterized on demand via `SDL3_ttf`.
   - Draws the entire terminal grid (backgrounds, glyphs, bold/italic/faint/inverse/strikethrough,
     and cursor) in a single instanced draw call into an offscreen texture (`iChannel0`).
2. **Pass 2 — Fullscreen Post-Process (`src/shaders/post.vert` + fragment shader)**
   - Renders a fullscreen triangle sampling `iChannel0` onto the window swapchain.
   - Defaults to `src/shaders/post_passthrough.frag`; pass `--crt` for `src/shaders/post_crt.frag`
     (4-tap phosphor bloom, scanlines, vignette, and cursor halo) or `--shader <path.spv>`
     for any custom shader.

## Post-Processing Shader ABI

Custom GLSL 450 fragment shaders must declare SDL3 GPU's SPIR-V fragment descriptor sets:

```glsl
#version 450

layout(set = 2, binding = 0) uniform sampler2D iChannel0;

layout(std140, set = 3, binding = 0) uniform PostUniforms {
	vec4 iResolution; // xy = viewport px, zw = cell size px
	vec4 iTime;       // x = elapsed s, y = delta s, z = frame count, w = 0
	vec4 iCursor;     // xy = cursor px, zw = cursor size px (z = 0 if hidden)
	vec4 iBgColor;    // rgb = default background color, a = 1
};

layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 out_color;

void main() {
	out_color = texture(iChannel0, v_uv);
}
```

## Compiling & Running

Inside `nix develop`:

```sh
# Recompile built-in shaders after editing src/shaders/*.vert or src/shaders/*.frag
bash tools/compile_shaders.sh

# Compile and run a custom shader
glslc -fshader-stage=fragment my_effect.frag -o my_effect.frag.spv
./build/exousia --shader my_effect.frag.spv
```
