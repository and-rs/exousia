# Exousia

A Linux terminal emulator written in C3 using **libghostty-vt** for VT emulation
and **SDL3's GPU API** (`SDL_GPUDevice`) + **SDL3_ttf** for hardware-accelerated
instanced grid rendering and Ghostty/Kitty-style post-processing shaders.

## Run

From this directory (fonts are loaded from `assets/` and compiled SPIR-V shaders
from `shaders/compiled/`):

```sh
nix develop
bash scripts/compile_shaders.sh   # required after editing shaders/*.vert|*.frag
c3c test
c3c run
```

Useful CLI flags:

- `--crt`: enable the built-in CRT post-processing shader (4-tap phosphor bloom,
  scanlines, vignette, and animated cursor halo) over the rendered terminal grid.
- `--shader <path.spv>` (or `EXOUSIA_SHADER=<path.spv>`): load any custom SPIR-V
  fragment shader matching the post-processing uniform ABI (`iChannel0`,
  `iResolution`, `iTime`, `iCursor`, `iBgColor`).
- `--cols <N> --rows <N>`: set grid dimensions (default `80x24`).
- `--present-mode <mailbox|vsync|immediate>`: override swapchain present mode
  (defaults to `mailbox` when supported, otherwise `vsync`).
- `--bench-stats`: print frame render time statistics (`mean`, `median`, `p95`,
  `max`) to stderr on exit.
- `-e <cmd> [args...]`: run a command inside the PTY instead of `$SHELL`.

The pinned flake provides C3 0.8.7, `libghostty-vt` from the `vt-1.1.0`
libghostty flake, SDL3 3.4.20, SDL3_ttf 3.2.2, `shaderc` (`glslc`), and
`vulkan-loader`. `LIBRARY_PATH`/`LD_LIBRARY_PATH` are set by the dev shell.

## Layout

- `src/libghostty.c3`: hand-written typed C ABI layer for the used
  `libghostty-vt 1.1.0` functions, constants, and struct layouts.
- `src/sdl3.c3`: minimal typed C ABI declarations for SDL3 3.4.20 (windowing,
  events, GPU API) and SDL3_ttf 3.2.2, verified by layout tests.
- `src/gpu.c3`: SDL3 GPU renderer with a 1024×1024 RGBA8 glyph atlas (4 font
  style handles: regular/bold/italic/bold-italic), single-draw-call instanced
  cell grid pass into an offscreen scene texture, and a fullscreen
  post-processing shader pass onto the swapchain.
- `src/pty.c3`: `forkpty` shell / `-e` command (`TERM=xterm-256color`),
  nonblocking 64 KiB time-budgeted reads, outbound write queue, and direct-child
  cleanup.
- `src/terminal.c3`: libghostty VT handles, render-state extraction into GPU
  `CellInstance` structs, key encoder wiring, and queue-only write-PTY callback.
- `src/main.c3`: spawns the child before SDL3 init, parses CLI flags, routes
  SDL3 text/key events, and drives the dirty-aware main loop.
- `shaders/`: GLSL 450 sources (`grid.vert`, `grid.frag`, `post.vert`,
  `post_passthrough.frag`, `post_crt.frag`) and compiled SPIR-V in
  `shaders/compiled/`.
- `test/vt_test.c3`: headless tests for `libghostty-vt` and SDL3/GPU ABI struct
  layouts, VT control/SGR/render-state extraction, and key encoder error paths.
- `bench/` & `BENCHMARKS.md`: reproducible throughput/VT benchmarks and
  comparisons against Raylib (pre-migration), Alacritty, and Zellij 0.46's
  built-in terminal.
- `assets/`: bundled JetBrains Mono Regular with its OFL license.

## Custom Post-Processing Shaders

Pass 1 renders the entire terminal grid into an offscreen texture (`iChannel0`).
Pass 2 runs a fullscreen fragment shader (`shaders/post_passthrough.frag` by
default) with the following SDL3 GPU SPIR-V bindings:

```glsl
layout(set = 2, binding = 0) uniform sampler2D iChannel0;

layout(std140, set = 3, binding = 0) uniform PostUniforms {
    vec4 iResolution; // xy = viewport px, zw = cell size px
    vec4 iTime;       // x = elapsed s, y = delta s, z = frame count, w = 0
    vec4 iCursor;     // xy = cursor px, zw = cursor size px (z=0 if hidden)
    vec4 iBgColor;    // rgb = default background color, a = 1
};
```

Compile any custom shader with `glslc -fshader-stage=fragment my.frag -o my.frag.spv`
and run `./build/exousia --shader my.frag.spv`.

## Current Scope Limits

- No dynamic grid resize on window drag (initial `--cols`/`--rows` fixed), tabs,
  clipboard, config file, mouse reporting, or scrollback UI.
- Single-threaded PTY drain + render loop (see `BENCHMARKS.md` for headless vs.
  windowed headroom).
- One cell per grapheme (up to 63 UTF-8 bytes); no wide-glyph/emoji cell
  spanning yet. Supports bold, italic, faint, inverse, strikethrough, and
  block/bar/underline/hollow cursors.
