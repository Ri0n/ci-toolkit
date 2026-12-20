#!/usr/bin/env bash
# Fail closed rather than rebuilding or accepting a different SDK.
set -euo pipefail
image=$1
qt=$2
source_sha=$3
target=$4
host=$5
recipe=$6
actual=$(docker image inspect --format '{{.Os}}/{{.Architecture}}' "$image")
[[ "$actual" == linux/amd64 ]] || { echo "Unexpected image platform: $actual" >&2; exit 1; }
check_label() {
    local key=$1 expected=$2 actual
    actual=$(docker image inspect --format "{{index .Config.Labels \"$key\"}}" "$image")
    [[ "$actual" == "$expected" ]] || { echo "Image label $key: expected '$expected', got '$actual'" >&2; exit 1; }
}
prefix=io.github.rion.ci-toolkit.windows-cross
check_label "$prefix.qt-version" "$qt"
check_label "$prefix.qt-source-sha256" "$source_sha"
check_label "$prefix.qt-submodules" "$target"
check_label "$prefix.qt-host-modules" "$host"
check_label "$prefix.recipe" "$recipe"
