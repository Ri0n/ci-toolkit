#!/usr/bin/env bash
# Derive configuration identifiers from the exact recipe, not the caller's commit.
set -euo pipefail
context=$1
qt=$2
raw_modules=$3
ref=${4:-}
[[ "$qt" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Expected an exact numeric Qt version" >&2; exit 2; }
[[ "$raw_modules" != *$'\n'* && "$raw_modules" != *$'\r'* ]] || { echo "Invalid Qt module list" >&2; exit 2; }
read -r -a modules <<< "$raw_modules"
for module in "${modules[@]}"; do
    [[ "$module" =~ ^[a-z0-9][a-z0-9_+-]*$ ]] || { echo "Invalid Qt module: $module" >&2; exit 2; }
done
normalized=$(printf '%s\n' "${modules[@]}" | LC_ALL=C sort -u | paste -sd' ' -)
module_key=$(printf '%s' "$normalized" | sha256sum | cut -c1-16)
recipe=$(cd "$context" && find . -type f ! -name '*.pyc' ! -path '*/__pycache__/*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)
if [[ -n "$ref" ]]; then
    [[ "$ref" =~ ^[a-z0-9][a-z0-9./:_-]*@sha256:[0-9a-f]{64}$ ]] || {
        echo "image-ref must be an immutable registry reference with a SHA-256 digest" >&2
        exit 2
    }
fi
# A published digest also identifies the actual compiler/OS package snapshot.
cache_key=$(printf '%s\n' "$qt" "$normalized" "$recipe" "$ref" | sha256sum | cut -d' ' -f1)
printf 'modules=%s\nmodule-key=%s\nrecipe=%s\ncache-key=%s\n' "$normalized" "$module_key" "$recipe" "$cache_key"
