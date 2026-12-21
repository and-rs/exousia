#!/usr/bin/env bash
# Reproducible Exousia SDL3 GPU + headless libghostty-vt benchmark runner.
set -euo pipefail

c3c compile -O3 tools/bench/bench_tool.c3 src/sdl3.c3 -l SDL3 -o build/bench_tool
./build/bench_tool generate build/bench-log.txt

echo "=== 1. Exousia SDL3 GPU (80x24, passthrough) ==="
EXOUSIA_BENCH_LOG=build/bench-log.txt \
	EXOUSIA_BENCH_OUT=build/bench-sdl3-80x24.json \
	EXOUSIA_BENCH_WARMUP=2 EXOUSIA_BENCH_RUNS=10 \
	./build/exousia --bench-stats -e ./build/bench_tool throughput
cat build/bench-sdl3-80x24.json

echo ""
echo "=== 2. Exousia SDL3 GPU (80x24, --crt post-process shader) ==="
EXOUSIA_BENCH_LOG=build/bench-log.txt \
	EXOUSIA_BENCH_OUT=build/bench-sdl3-crt.json \
	EXOUSIA_BENCH_WARMUP=2 EXOUSIA_BENCH_RUNS=10 \
	./build/exousia --crt --bench-stats -e ./build/bench_tool throughput
cat build/bench-sdl3-crt.json

echo ""
echo "=== 3. Exousia SDL3 GPU (191x48, passthrough) ==="
EXOUSIA_BENCH_LOG=build/bench-log.txt \
	EXOUSIA_BENCH_OUT=build/bench-sdl3-191x48.json \
	EXOUSIA_BENCH_WARMUP=2 EXOUSIA_BENCH_RUNS=10 \
	./build/exousia --cols 191 --rows 48 --bench-stats -e ./build/bench_tool throughput
cat build/bench-sdl3-191x48.json

echo ""
echo "=== 4. Headless libghostty-vt microbenchmark ==="
c3c compile -O3 tools/bench/vt_bench.c3 src/libghostty.c3 src/sdl3.c3 -l ghostty-vt -l SDL3 -o build/vt_bench
./build/vt_bench build/bench-log.txt
