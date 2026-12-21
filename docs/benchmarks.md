# Exousia Benchmarks

This document records published performance baselines for **Alacritty** and the **Zellij built-in terminal** (`zellij terminal`, introduced in Zellij 0.46), alongside Exousia's own pre-migration (**Raylib**) and post-migration (**SDL3 GPU + shaders**) measurements and headless `libghostty-vt` engine ceilings.

---

## 1. Published Reference Baselines (Alacritty & Zellij Built-in Terminal)

### A. `imsnif/benchmark-methodology` (Zellij 0.46 Built-in Terminal vs. Alacritty, Ghostty, Kitty)

Source: [`github.com/imsnif/benchmark-methodology`](https://github.com/imsnif/benchmark-methodology) (measured 2026-11-09).

- **Hardware / OS:** AMD Ryzen 7 7840U with Radeon 780M Graphics, Linux `6.12.12-amd64` `x86_64`.
- **Output throughput methodology:** `cat log.txt` (8,388,705 bytes, 36,260 lines of colored logs with 16/256/24-bit SGR, OSC 8 hyperlinks, CJK, ZWJ emoji, combining marks, and RTL text) followed by DSR `ESC [ 6 n` (`sync-cat.sh`), waiting for the terminal's cursor-position reply so parsing is guaranteed complete. Timed with `hyperfine 1.19.0` under Wayland (KDE Plasma) at **191×48** cells across 16 rotating rounds × 10 runs = **160 runs/terminal** (1 MB = 1,000,000 bytes).
- **Typing latency methodology:** [Typometer](https://github.com/pavelfatin/typometer) 1.0.1 under X11 + `openbox` (no compositor), DejaVu Sans Mono 12, synchronous mode, 3 sessions × 200 keypresses = **600 keypresses/terminal**.

#### Published Output Throughput (8.39 MB colored log + DSR, 191×48)

| Terminal                              |   Mean ± Stdev |       Speed | Notes                                                          |
| ------------------------------------- | -------------: | ----------: | -------------------------------------------------------------- |
| **Alacritty 0.15.1**                  | **139 ± 8 ms** | **60 MB/s** | Separate PTY/parse & GPU render threads                        |
| **Zellij 0.46.0** (`zellij terminal`) | **183 ± 9 ms** | **46 MB/s** | Built-in standalone terminal (`initial_rows 50` → 48-row pane) |
| Kitty 0.50.0 _(context)_              |     132 ± 7 ms |     64 MB/s | Same suite                                                     |
| Ghostty 1.4.0 _(context)_             |    347 ± 33 ms |     24 MB/s | Built from tag `v1.4.0` (`-Doptimize=ReleaseFast`)             |

#### Published Typing Latency (Typometer, X11 uncomposited, 600 keypresses)

| Terminal                              |     Mean ± Stdev |  Median |    Min |     Max |
| ------------------------------------- | ---------------: | ------: | -----: | ------: |
| **Alacritty 0.15.1**                  | **4.4 ± 0.4 ms** |  4.4 ms | 3.0 ms |  5.6 ms |
| **Zellij 0.46.0** (`zellij terminal`) | **4.4 ± 0.4 ms** |  4.5 ms | 3.0 ms |  5.4 ms |
| Ghostty 1.4.0 _(context)_             |    12.2 ± 1.8 ms | 12.0 ms | 9.5 ms | 29.3 ms |
| Kitty 0.50.0 _(context)_              |    16.6 ± 7.2 ms | 12.5 ms | 9.6 ms | 30.9 ms |

### B. Alacritty `vtebench` Published Reference

Source: [`alacritty/vtebench`](https://github.com/alacritty/vtebench) methodology & published comparative `vtebench` runs (Warp terminal benchmark report). Note the official `vtebench` disclaimer: it stresses PTY read/parse throughput only, not input latency or visual frame rate. Lower milliseconds = faster.

| `vtebench` Payload        | Alacritty Avg | Alacritty P90 | Workload                            |
| ------------------------- | ------------: | ------------: | ----------------------------------- |
| `dense_cells`             |       7.25 ms |          8 ms | Dense cell/style grid updates       |
| `scrolling`               |      31.75 ms |         32 ms | Full-screen scrolling throughput    |
| `scrolling_fullscreen`    |      37.36 ms |         41 ms | Fullscreen scrolling                |
| `scrolling_bottom_region` |      29.10 ms |         30 ms | Bottom scroll region                |
| `scrolling_top_region`    |      84.42 ms |         85 ms | Top scroll region                   |
| `unicode`                 |      16.78 ms |         20 ms | Multi-byte Unicode & width handling |

---

## 2. Exousia Benchmarks (Before & After SDL3 GPU Migration)

### Test Environment

- **CPU:** 12th Gen Intel Core i9-12900H (20 logical cores)
- **OS / Display:** NixOS Linux `7.3.8-xanmod1` `x86_64`, Wayland session (`WAYLAND_DISPLAY=wayland-1`)
- **Toolchain / Libraries:** C3 `0.8.7` (`-O3`), `libghostty-vt` `1.1.0-dev+58deb5f-nix`, Raylib `6.2` (before) → SDL3 `3.4.20` (Vulkan GPU backend) + SDL3_ttf `3.2.2` + `shaderc` `2026.1` (after)
- **Workload:** `tools/bench/bench_tool.c3` (`bench_tool generate`) generates a deterministic **8,388,705-byte** (25,980-line) colored log reproducing `imsnif/benchmark-methodology`'s feature mix (dim timestamps, 16/256/24-bit SGR, OSC 8 hyperlinks, CJK, ZWJ emoji, combining marks, RTL Hebrew/Arabic, italic/dim/strikethrough/curly & dotted underlines). Timed inside the PTY with `tools/bench/sync_cat.sh` (`cat` + `ESC[6n]` DSR cursor-position reply), 2 warm-up runs + 10 timed runs via `bench_tool throughput`.

### A. Windowed End-to-End Output Throughput (8.39 MB Colored Log + DSR)

| Exousia Configuration                             | Grid   |         Mean ± Stdev |          Median (Min–Max) |          Speed | Frame Time (Median / P95) | Speedup vs. Raylib |
| ------------------------------------------------- | ------ | -------------------: | ------------------------: | -------------: | ------------------------: | -----------------: |
| **Raylib v0 (pre-migration, `-O3`)**              | 80×24  | **1213.3 ± 37.4 ms** | 1208.6 ms (1166.6–1282.9) |  **6.91 MB/s** |         _(60 FPS capped)_ |               1.0× |
| **SDL3 GPU (passthrough shader, `-O3`)**          | 80×24  |   **131.5 ± 8.9 ms** |    133.4 ms (115.4–145.5) | **63.79 MB/s** |     **1.99 ms / 4.87 ms** |           **9.2×** |
| **SDL3 GPU (`--crt` post-process shader, `-O3`)** | 80×24  |  **145.4 ± 13.9 ms** |    142.2 ms (127.4–169.2) | **57.67 MB/s** |     **2.15 ms / 6.15 ms** |           **8.3×** |
| **SDL3 GPU (passthrough shader, `-O3`)**          | 191×48 |  **137.6 ± 12.2 ms** |    139.2 ms (115.1–157.9) | **60.98 MB/s** |     **2.00 ms / 5.46 ms** |           **8.8×** |

### B. Headless `libghostty-vt` Engine Ceiling (`tools/bench/vt_bench.c3`, `-O3`)

Direct in-process `libghostty::terminal_vt_write` + `render_state_update` + `render_state_clean` (no PTY pipe, no `cat` subprocess, no GPU swapchain):

| Headless Workload                             | Grid   | Payload Size |              Mean Time |            Speed |
| --------------------------------------------- | ------ | -----------: | ---------------------: | ---------------: |
| Colored log (`build/bench-log.txt`)           | 80×24  |  8,388,705 B | 55.04 ms (54.61–55.67) |   **152.4 MB/s** |
| Colored log (`build/bench-log.txt`)           | 191×48 |  8,388,705 B | 39.14 ms (38.84–39.79) |   **214.3 MB/s** |
| Synthetic `dense_cells` (truecolor SGR)       | 80×24  |  2,000,115 B |                1.71 ms | **1,167.0 MB/s** |
| Synthetic `scrolling` (ASCII lines)           | 80×24  |  2,000,000 B |                1.08 ms | **1,853.0 MB/s** |
| Synthetic `unicode` (CJK + ZWJ emoji + marks) | 80×24  |  2,000,035 B |               10.63 ms |   **188.1 MB/s** |

---

## 3. Analysis & Comparison

1. **Raylib v0 → SDL3 GPU is a 9.2× throughput jump on the exact same machine (`6.91 MB/s` → `63.79 MB/s`).**
   - Every Raylib v0 run landed on an exact multiple of `16.67 ms` because Raylib's `set_target_fps(60)` coupled the PTY drain loop to 60 Hz and `READS_PER_FRAME = 32` × 4 KiB imposed a hard `7.68 MB/s` ceiling, while drawing every cell individually on the CPU via `DrawTextEx`.
   - The SDL3 GPU pipeline replaces per-cell CPU draw calls with a **single instanced GPU draw call** (96-byte `CellInstance` storage buffer + 1024×1024 RGBA8 glyph atlas) followed by a **fullscreen post-processing shader pass**, paired with a 64 KiB buffer and 4 ms per-iteration PTY drain budget.
2. **Post-processing shader cost is tiny (`+0.16 ms` median frame time).**
   - Enabling `--crt` (4-tap phosphor bloom + scanlines + vignette + animated cursor glow over the rendered grid texture) adds only **~0.16 ms** median frame time (`1.99 ms` → `2.15 ms`) and retains **57.67 MB/s** sustained throughput.
   - Scaling the grid **4.8×** from `80×24` (1,920 cells) to `191×48` (9,168 cells) barely moves median frame time (`1.99 ms` → `2.00 ms`) because the entire grid is still one storage buffer upload and one instanced draw call.
3. **Contextual comparison with Alacritty & Zellij 0.46 (with hardware caveats):**
   - **Throughput:** Exousia SDL3 GPU at `191×48` achieves **60.98 MB/s (`137.6 ms`)**, right in the same ballpark as published **Alacritty 0.15.1 (`60 MB/s`, `139 ms`)** and ahead of **Zellij 0.46.0 (`46 MB/s`, `183 ms`)**. _Caveat:_ our machine (i9-12900H) differs from `imsnif`'s laptop (Ryzen 7 7840U) and `tools/bench/bench_tool.c3` emits 25,980 lines vs. `imsnif`'s 36,260 lines, so cross-machine numbers are directional rather than a controlled head-to-head race.
   - **Latency:** Published Alacritty and Zellij 0.46 both hit **`4.4 ms`** end-to-end key-to-photon latency under uncomposited X11 Typometer. We did not run X11 Typometer on this Wayland session; instead, we instrumented Exousia's CPU+GPU render/present stage (`median 1.99 ms`, `MAILBOX` swapchain, `allowed_frames_in_flight = 1`, instant event wake). True key-to-photon latency also includes OS input + Wayland compositor scanout.
   - **Next architectural win:** Headless `libghostty-vt` runs at **214.3 MB/s** (`39.1 ms`) on this CPU while windowed Exousia runs at **61.0 MB/s** (`137.6 ms`). Moving PTY reading and `libghostty` parsing onto a dedicated background thread (decoupled from swapchain presentation, as Alacritty and Zellij do) is the clearest path to closing that gap.

---

## 4. Reproducing the Benchmarks

Inside the Nix dev shell (`nix develop`):

```sh
bash tools/compile_shaders.sh
c3c build -O3
bash tools/bench/run_all.sh
```
