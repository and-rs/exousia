#!/usr/bin/env bash
# Verify formatting hygiene for C3 source files:
# - Tab indentation only (no leading spaces)
# - LF line endings (no CR)
# - No trailing whitespace
# - Final trailing newline
set -euo pipefail

bad=0
while IFS= read -r -d '' file; do
	if [[ ! -e "$file" ]]; then
		continue
	fi
	if grep -q $'\r' "$file"; then
		echo "c3 hygiene: CRLF line ending in $file" >&2
		bad=1
	fi
	if grep -nE '^ +' "$file" >/dev/null; then
		echo "c3 hygiene: space indentation found (use tabs) in $file:" >&2
		grep -nE '^ +' "$file" | head -5 >&2
		bad=1
	fi
	if grep -nE '[[:blank:]]+$' "$file" >/dev/null; then
		echo "c3 hygiene: trailing whitespace in $file:" >&2
		grep -nE '[[:blank:]]+$' "$file" | head -5 >&2
		bad=1
	fi
	if [[ -s "$file" && -n "$(tail -c 1 "$file")" ]]; then
		echo "c3 hygiene: missing final newline in $file" >&2
		bad=1
	fi
done < <(git ls-files --cached --others --exclude-standard -z -- '*.c3')

if ((bad != 0)); then
	exit 1
fi
