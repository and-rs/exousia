#!/usr/bin/env python3
"""Generate a deterministic ~8 MB colored terminal log workload matching the
characteristics of imsnif/benchmark-methodology's log.txt (8,388,705 bytes):
dim timestamps, severity colors, 256-color worker tags, OSC 8 hyperlinks,
tabs, CJK text, emoji (skin tones, flags, ZWJ families), combining marks,
RTL Hebrew/Arabic with vowel marks, and 16/256/24-bit colors + SGR styles.
"""

import os
import sys

TARGET_BYTES = 8_388_705

LEVELS = [
    ("\x1b[32mINFO \x1b[0m", "request completed"),
    ("\x1b[33mWARN \x1b[0m", "slow upstream response"),
    ("\x1b[1;31mERROR\x1b[0m", "retry budget exceeded"),
    ("\x1b[36mDEBUG\x1b[0m", "cache lookup hit"),
]

SAMPLES = [
    "处理请求 東京サーバー 서울노드",
    "deploy 👍🏽 🚀 🇯🇵 👨‍👩‍👧‍👦 ok",
    "a\u0301e\u0302\u0323o\u0308\u0304\u0327 שָׁלוֹם مَرْحَبًا",
    "\x1b[3;38;2;255;160;64;48;5;236mstyled\x1b[0m \x1b[9mdeprecated\x1b[0m \x1b[4:3;58;2;255;80;80mcurly\x1b[0m \x1b[4:4;58;5;39mdotted\x1b[0m",
]


def main() -> None:
    out_path = sys.argv[1] if len(sys.argv) > 1 else "build/bench-log.txt"
    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
    total = 0
    i = 0
    with open(out_path, "wb") as f:
        while total < TARGET_BYTES:
            lvl, msg = LEVELS[i % len(LEVELS)]
            worker_color = 33 + (i % 190)
            sample = SAMPLES[i % len(SAMPLES)]
            ts = f"2026-11-09T12:{(i // 3600) % 60:02d}:{(i // 60) % 60:02d}.{i % 1000:03d}Z"
            path = f"/var/log/exousia/shard-{i % 16}/req-{i % 10000}.log"
            osc8 = f"\x1b]8;;file://{path}\x1b\\\x1b[38;2;120;190;255m{path}\x1b[0m\x1b]8;;\x1b\\"
            line = (
                f"\x1b[2m{ts}\x1b[0m\t"
                f"{lvl}\t"
                f"\x1b[38;5;{worker_color}m[worker-{i % 16:02d}]\x1b[0m\t"
                f"\x1b[35mid=\x1b[1;37m{i:06d}\x1b[0m\t"
                f"\x1b[36mpath=\x1b[0m{osc8}\t"
                f"{msg}: {sample}\n"
            ).encode("utf-8")
            if total + len(line) > TARGET_BYTES:
                rem = TARGET_BYTES - total
                if rem > 1:
                    f.write(b"x" * (rem - 1) + b"\n")
                else:
                    f.write(b"\n")
                total = TARGET_BYTES
                break
            f.write(line)
            total += len(line)
            i += 1
    print(f"generated {out_path}: {total} bytes, {i} lines")


if __name__ == "__main__":
    main()
