#!/usr/bin/env bash
# Unified Exousia verification suite.
# Usage: bash tools/check.sh [all|names|c3_hygiene|shaders]
set -euo pipefail

check_names() {
	local bad=0
	while IFS= read -r -d '' path; do
		if [[ ! -e "$path" ]]; then
			continue
		fi
		if [[ "$path" == "README.md" || "$path" == "LICENSE" ]]; then
			continue
		fi
		IFS='/' read -r -a parts <<<"$path"
		for part in "${parts[@]}"; do
			if [[ "$part" == .* ]]; then
				continue
			fi
			if [[ ! "$part" =~ ^[a-z0-9_]+(\.[a-z0-9_]+)*$ ]]; then
				echo "naming violation (expected snake_case): $path (segment '$part')" >&2
				bad=1
				break
			fi
		done
	done < <(git ls-files --cached --others --exclude-standard -z)
	return "$bad"
}

check_c3_hygiene() {
	local bad=0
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
	return "$bad"
}

check_shaders() (
	local tmp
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
			echo "shader mismatch: $expected is out of date with $src (run: bash tools/compile_shaders.sh)" >&2
			return 1
		fi
	}

	compile_and_compare vertex src/shaders/grid.vert src/shaders/compiled/grid.vert.spv
	compile_and_compare fragment src/shaders/grid.frag src/shaders/compiled/grid.frag.spv
	compile_and_compare vertex src/shaders/post.vert src/shaders/compiled/post.vert.spv
	compile_and_compare fragment src/shaders/post_passthrough.frag src/shaders/compiled/post_passthrough.frag.spv
	compile_and_compare fragment src/shaders/post_crt.frag src/shaders/compiled/post_crt.frag.spv
)

check_all() {
	echo "==> Checking snake_case filenames"
	check_names

	echo "==> Checking C3 formatting hygiene"
	check_c3_hygiene

	echo "==> Checking treefmt formatting"
	treefmt --fail-on-change

	echo "==> Running shellcheck"
	mapfile -d '' sh_files < <(git ls-files --cached --others --exclude-standard -z -- '*.sh')
	if ((${#sh_files[@]} > 0)); then
		shellcheck "${sh_files[@]}"
	fi

	echo "==> Checking SPIR-V shader freshness"
	check_shaders

	echo "==> Running C3 test suite"
	c3c test
}

case "${1:-all}" in
all) check_all ;;
names) check_names ;;
c3_hygiene) check_c3_hygiene ;;
shaders) check_shaders ;;
*)
	echo "usage: tools/check.sh [all|names|c3_hygiene|shaders]" >&2
	exit 1
	;;
esac
