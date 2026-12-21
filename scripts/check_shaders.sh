#!/usr/bin/env bash
# Verify compiled SPIR-V shaders in shaders/compiled/ match GLSL sources.
set -euo pipefail

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

compile_and_compare() {
	local stage="$1"
	local src="$2"
	local expected="$3"
	local out
	out="$tmp/$(basename "$expected")"
	glslc -fshader-stage="$stage" "$src" -o "$out"
	if ! cmp -s "$out" "$expected"; then
		echo "shader mismatch: $expected is out of date with $src (run: bash scripts/compile_shaders.sh)" >&2
		return 1
	fi
}

compile_and_compare vertex shaders/grid.vert shaders/compiled/grid.vert.spv
compile_and_compare fragment shaders/grid.frag shaders/compiled/grid.frag.spv
compile_and_compare vertex shaders/post.vert shaders/compiled/post.vert.spv
compile_and_compare fragment shaders/post_passthrough.frag shaders/compiled/post_passthrough.frag.spv
compile_and_compare fragment shaders/post_crt.frag shaders/compiled/post_crt.frag.spv
