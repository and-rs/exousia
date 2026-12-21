#!/usr/bin/env python3
"""Runs inside a terminal's PTY (e.g. via SHELL=... or -e ...) to time
synchronized 8 MB colored log output throughput matching
imsnif/benchmark-methodology: cat <log> + ESC[6n DSR cursor position reply.
Writes a JSON report to $EXOUSIA_BENCH_OUT (default: build/bench-throughput.json).
"""

import json
import os
import statistics
import subprocess
import sys
import time


def main() -> None:
    log_file = os.environ.get("EXOUSIA_BENCH_LOG", "build/bench-log.txt")
    out_file = os.environ.get("EXOUSIA_BENCH_OUT", "build/bench-throughput.json")
    warmup = int(os.environ.get("EXOUSIA_BENCH_WARMUP", "2"))
    runs = int(os.environ.get("EXOUSIA_BENCH_RUNS", "10"))
    sync_cat = os.path.abspath("bench/sync-cat.sh")

    size_bytes = os.path.getsize(log_file)
    # Wait briefly for initial window setup, then reset & clear screen.
    time.sleep(0.5)
    sys.stdout.write("\x1b[m\x1b[?1l\x1b[r\x1b[H\x1b[2J")
    sys.stdout.flush()

    for _ in range(warmup):
        subprocess.run(["bash", sync_cat, log_file], check=True)

    times = []
    for _ in range(runs):
        t0 = time.perf_counter()
        subprocess.run(["bash", sync_cat, log_file], check=True)
        t1 = time.perf_counter()
        times.append(t1 - t0)

    mean_s = statistics.mean(times)
    stdev_s = statistics.stdev(times) if len(times) > 1 else 0.0
    median_s = statistics.median(times)
    min_s = min(times)
    max_s = max(times)
    # Match imsnif/benchmark-methodology: 1 MB = 1,000,000 bytes
    mb_per_s = (size_bytes / 1_000_000.0) / mean_s

    report = {
        "bytes": size_bytes,
        "warmup": warmup,
        "runs": runs,
        "times_s": times,
        "mean_ms": mean_s * 1000.0,
        "stdev_ms": stdev_s * 1000.0,
        "median_ms": median_s * 1000.0,
        "min_ms": min_s * 1000.0,
        "max_ms": max_s * 1000.0,
        "mb_per_s": mb_per_s,
    }
    os.makedirs(os.path.dirname(out_file) or ".", exist_ok=True)
    with open(out_file, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)


if __name__ == "__main__":
    main()
