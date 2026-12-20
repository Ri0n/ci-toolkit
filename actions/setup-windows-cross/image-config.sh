#!/usr/bin/env bash
# Identify precisely the toolkit recipe and requested target/host Qt modules.
set -euo pipefail
context=$1
qt=$2
source_sha=$3
raw_target=$4
raw_host=$5
ref=${6:-}
[[ "$qt" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Expected an exact numeric Qt version" >&2; exit 2; }
[[ "$source_sha" =~ ^[0-9a-f]{64}$ ]] || { echo "Expected Qt source SHA-256" >&2; exit 2; }
[[ "$raw_target" =~ ^[a-z0-9][a-z0-9_+-]*(,[a-z0-9][a-z0-9_+-]*)*$ ]] || { echo "Invalid target Qt submodules" >&2; exit 2; }
[[ "$raw_host" != *$'\n'* && "$raw_host" != *$'\r'* ]] || { echo "Invalid host Qt modules" >&2; exit 2; }
read -ra host_modules <<< "$raw_host"
for module in "${host_modules[@]}"; do
    [[ "$module" =~ ^[a-z0-9][a-z0-9_+-]*$ ]] || { echo "Invalid host module: $module" >&2; exit 2; }
done
if [[ -n "$ref" ]]; then
    [[ "$ref" =~ ^[a-z0-9][a-z0-9./:_-]*@sha256:[0-9a-f]{64}$ ]] || {
        echo "image-ref must be an immutable registry reference with a SHA-256 digest" >&2
        exit 2
    }
fi
target=$(tr ',' '\n' <<< "$raw_target" | LC_ALL=C sort -u | paste -sd, -)
host=$(printf '%s\n' "${host_modules[@]}" | LC_ALL=C sort -u | paste -sd' ' -)
recipe=$(cd "$context" && find . -type f ! -name '*.pyc' ! -path '*/__pycache__/*' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)
configuration=$(printf '%s\n' "$qt" "$source_sha" "$target" "$host" "$recipe" | sha256sum | cut -c1-16)
cache_key=$(printf '%s\n' "$configuration" "$ref" | sha256sum | cut -c1-16)
printf 'qt-version=%s\nsource-sha=%s\ntarget-modules=%s\nhost-modules=%s\nrecipe=%s\nconfiguration=%s\ncache-key=%s\n' \
    "$qt" "$source_sha" "$target" "$host" "$recipe" "$configuration" "$cache_key"
