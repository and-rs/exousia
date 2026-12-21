#!/usr/bin/env bash
# Enforce strict snake_case across all non-ignored repository paths.
# Exemptions: dotfiles/dotdirs (e.g. .gitignore, .editorconfig, .github)
# and standard root files README.md and LICENSE.
set -euo pipefail

bad=0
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

if ((bad != 0)); then
	exit 1
fi
