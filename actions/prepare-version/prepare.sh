#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
version="${CI_INPUT_VERSION:-}"
version="${version#v}"
if [[ -z "$version" && -f .version ]]; then
    version=$(tr -d '[:space:]' < .version)
    version="${version#v}"
fi
if [[ -z "$version" ]]; then
    version=$(bash "$script_dir/ci-version.sh")
fi
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
    echo "::error::Cannot resolve a valid numeric version" >&2
    exit 1
fi
printf '%s\n' "$version" > .version
printf 'version=%s\n' "$version" >> "$GITHUB_OUTPUT"
echo "Build version: $version"
