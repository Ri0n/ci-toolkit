#!/usr/bin/env bash
# Configure any CMake project with the x86_64 MinGW Qt SDK.
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
qt_target=${WINDOWS_QT_TARGET:-/opt/qt-target/current}
qt_host=${QT_HOST_PATH:-/opt/qt-host/current}
extra_roots=${WINDOWS_EXTRA_ROOTS:-}
test -f "$qt_target/lib/cmake/Qt6/Qt6Config.cmake"
test -x "$qt_host/libexec/moc"
build_dir=${WINDOWS_BUILD_DIR:-build-windows-x86_64}
mkdir -p "$build_dir"
build_dir=$(cd "$build_dir" && pwd)
# Nested ExternalProject/try_compile builds can reuse the generated toolchain.
toolchain="$build_dir/ci-windows-toolchain.cmake"
cmake_set() {
    [[ "$2" != *']==]'* ]] || { echo "Unsupported toolchain path: $2" >&2; exit 1; }
    printf 'set(%s [==[%s]==])\n' "$1" "$2"
}
{
    cmake_set WINDOWS_QT_TARGET "$qt_target"
    cmake_set WINDOWS_EXTRA_ROOTS "$extra_roots"
    cmake_set QT_HOST_PATH "$qt_host"
    printf 'include([==[%s/toolchain.cmake]==])\n' "$script_dir"
} > "$toolchain"
exec cmake -S "${WINDOWS_SOURCE_DIR:-.}" -B "$build_dir" -G Ninja \
    "-DCMAKE_TOOLCHAIN_FILE=$toolchain" \
    "-DCMAKE_PREFIX_PATH=$qt_target${extra_roots:+;$extra_roots}" \
    "-DQt6_DIR=$qt_target/lib/cmake/Qt6" "-DQT_HOST_PATH=$qt_host" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache \
    "$@"
