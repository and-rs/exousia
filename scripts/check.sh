#!/usr/bin/env bash
# Run the full Exousia verification suite (naming, formatting, linting, shaders, tests).
set -euo pipefail

echo "==> Checking snake_case filenames"
bash scripts/check_names.sh

echo "==> Checking C3 formatting hygiene"
bash scripts/check_c3_hygiene.sh

echo "==> Checking treefmt formatting"
treefmt --fail-on-change

echo "==> Running shellcheck"
mapfile -d '' sh_files < <(git ls-files --cached --others --exclude-standard -z -- '*.sh')
if ((${#sh_files[@]} > 0)); then
	shellcheck "${sh_files[@]}"
fi

echo "==> Checking SPIR-V shader freshness"
bash scripts/check_shaders.sh

echo "==> Running C3 test suite"
c3c test
