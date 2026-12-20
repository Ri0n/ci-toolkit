#!/usr/bin/env bash
# Link using the frozen image and check that the output really targets Win64.
set -euo pipefail
image=$1
root=$(cd "$(dirname "$0")/../.." && pwd)
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
docker run --rm --network none --user "$(id -u):$(id -g)" -e HOME=/tmp \
    -e WINDOWS_SOURCE_DIR=/src/tests/windows -e WINDOWS_BUILD_DIR=/build \
    -v "$root:/src:ro" -v "$build:/build" -w /build "$image" bash -euc '
      bash /opt/ci-toolkit/windows/configure.sh
      cmake --build /build --parallel 4
      exe=/build/windows_smoke.exe
      x86_64-w64-mingw32-objdump -f "$exe" | grep -F "file format pei-x86-64"
      x86_64-w64-mingw32-objdump -p "$exe" | grep -F "DLL Name: Qt6Core.dll"
    '
