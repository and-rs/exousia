#!/usr/bin/env bash
# Synchronized output throughput probe matching imsnif/benchmark-methodology:
# emits the payload and waits for the terminal's DSR cursor-position reply
# (ESC [ 6 n -> ESC [ row ; col R) so parsing/processing has actually finished.
set -euo pipefail

LOG_FILE="${1:?usage: sync-cat.sh <log-file>}"

exec </dev/tty >/dev/tty
saved="$(stty -g)"
trap 'stty "$saved" 2>/dev/null || true' EXIT
stty -echo -icanon
cat "$LOG_FILE"
printf '\033[6n'
IFS= read -r -s -d R _
stty "$saved"
trap - EXIT
