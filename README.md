# Exousia

[![C3](https://img.shields.io/badge/C3-0.8.7-2b7489?style=flat)](https://c3-lang.org)
[![libghostty-vt](https://img.shields.io/badge/libghostty--vt-1.1.0-4c566a?style=flat)](https://github.com/ghostty-org/ghostty)
[![SDL3 GPU](https://img.shields.io/badge/SDL3_GPU-3.4.20-1b3a57?style=flat)](https://libsdl.org)
[![Nix Flake](https://img.shields.io/badge/Nix-Flake-5277c3?style=flat&logo=nixos&logoColor=white)](https://nixos.org)
[![License](https://img.shields.io/badge/License-Apache_2.0-blue?style=flat)](LICENSE)

A minimal Linux terminal emulator written in C3 using **libghostty-vt** for VT emulation and **SDL3 GPU** for single-draw-call instanced rendering with custom post-processing shaders.

## Quick Start

```sh
nix develop
c3c build -O3
./build/exousia          # default passthrough shader
./build/exousia --crt    # built-in CRT bloom + scanlines shader
```

## CLI Flags

| Flag | Description |
|---|---|
| `--crt` | Enable the built-in CRT post-processing shader |
| `--shader <path.spv>` | Load a custom SPIR-V fragment shader (`EXOUSIA_SHADER` also supported) |
| `--cols <N> --rows <N>` | Set grid dimensions (default `80×24`) |
| `--present-mode <mode>` | Swapchain mode: `mailbox` (default when supported), `vsync`, or `immediate` |
| `--bench-stats` | Print frame render timing summary (`mean`/`median`/`p95`/`max`) on exit |
| `-e <cmd> [args...]` | Run a command inside the PTY instead of `$SHELL` |

## Documentation

- [docs/roadmap.md](docs/roadmap.md) — architecture vision, 3-mode UX, native flash/visual mode, daemon, and phases
- [docs/shaders.md](docs/shaders.md) — two-pass SDL3 GPU pipeline and custom shader ABI
- [docs/benchmarks.md](docs/benchmarks.md) — Raylib vs. SDL3 GPU, Alacritty, and Zellij 0.46 benchmarks
- [docs/guidelines.md](docs/guidelines.md) — formatting pipeline (`nix fmt`), `snake_case` naming, and conventions
