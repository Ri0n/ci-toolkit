#!/usr/bin/env bash
# Never substitute a mismatching prebuilt environment with a local rebuild.
set -euo pipefail
image=$1
qt=$2
modules=$3
recipe=$4
actual=$(docker image inspect --format '{{.Os}}/{{.Architecture}}' "$image")
[[ "$actual" == linux/amd64 ]] || { echo "Unexpected image platform: $actual" >&2; exit 1; }
check_label() {
    local key=$1 expected=$2 actual
    actual=$(docker image inspect --format "{{index .Config.Labels \"$key\"}}" "$image")
    [[ "$actual" == "$expected" ]] || { echo "Image label $key: expected '$expected', got '$actual'" >&2; exit 1; }
}
prefix=io.github.rion.ci-toolkit.osxcross
check_label "$prefix.qt-version" "$qt"
check_label "$prefix.qt-modules" "$modules"
check_label "$prefix.recipe" "$recipe"
