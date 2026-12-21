#!/usr/bin/env bash
# Compile Exousia's GLSL 450 shaders to SPIR-V for the SDL3 GPU backend.
set -euo pipefail

OUT_DIR="shaders/compiled"
mkdir -p "$OUT_DIR"

glslc -fshader-stage=vertex   shaders/grid.vert             -o "$OUT_DIR/grid.vert.spv"
glslc -fshader-stage=fragment shaders/grid.frag             -o "$OUT_DIR/grid.frag.spv"
glslc -fshader-stage=vertex   shaders/post.vert             -o "$OUT_DIR/post.vert.spv"
glslc -fshader-stage=fragment shaders/post_passthrough.frag -o "$OUT_DIR/post_passthrough.frag.spv"
glslc -fshader-stage=fragment shaders/post_crt.frag         -o "$OUT_DIR/post_crt.frag.spv"

ls -lh "$OUT_DIR"/*.spv
