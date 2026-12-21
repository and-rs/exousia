#!/usr/bin/env bash
# Compile Exousia's GLSL 450 shaders to SPIR-V for the SDL3 GPU backend.
set -euo pipefail

OUT_DIR="src/shaders/compiled"
mkdir -p "$OUT_DIR"

glslc -fshader-stage=vertex src/shaders/grid.vert -o "$OUT_DIR/grid.vert.spv"
glslc -fshader-stage=fragment src/shaders/grid.frag -o "$OUT_DIR/grid.frag.spv"
glslc -fshader-stage=vertex src/shaders/post.vert -o "$OUT_DIR/post.vert.spv"
glslc -fshader-stage=fragment src/shaders/post_passthrough.frag -o "$OUT_DIR/post_passthrough.frag.spv"
glslc -fshader-stage=fragment src/shaders/post_crt.frag -o "$OUT_DIR/post_crt.frag.spv"

ls -lh "$OUT_DIR"/*.spv
