#!/usr/bin/env bash
# Configure any CMake project using Linux Qt tools and macOS target libraries.
set -euo pipefail
if (( $# < 2 )); then
    echo "Usage: $0 {arm64|x86_64} DEPLOYMENT_TARGET [CMake options...]" >&2
    exit 2
fi
arch=$1
target=$2
shift 2
case "$arch" in
    arm64) wrapper=oa64-clang; tool_arch=aarch64 ;;
    x86_64) wrapper=o64-clang; tool_arch=x86_64 ;;
    *) echo "Unsupported architecture: $arch" >&2; exit 2 ;;
esac
[[ "$target" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || {
    echo "Invalid deployment target: $target" >&2; exit 2;
}
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
root=${OSXCROSS_ROOT:-/osxcross}
qt_target=${OSXCROSS_QT_TARGET:-/opt/qt-target/current}
qt_host=${OSXCROSS_QT_HOST:-/opt/qt-host/current}
extra_roots=${OSXCROSS_EXTRA_ROOTS:-}
compiler="$root/bin/$wrapper"
test -x "$compiler"
test -x "$compiler++"
shopt -s nullglob
if [[ -n "${OSXCROSS_SYSROOT:-}" ]]; then
    sysroot=$OSXCROSS_SYSROOT
else
    sdks=("$root"/SDK/MacOSX*.sdk)
    if (( ${#sdks[@]} != 1 )); then
        echo "Expected exactly one macOS SDK; set OSXCROSS_SYSROOT explicitly" >&2
        exit 1
    fi
    sysroot=${sdks[0]}
fi
test -d "$sysroot"
tools=("$root"/bin/"$tool_arch"-apple-darwin*-ar)
if [[ "$arch" == arm64 && ${#tools[@]} == 0 ]]; then
    tools=("$root"/bin/arm64-apple-darwin*-ar)
fi
if (( ${#tools[@]} != 1 )); then
    echo "Expected exactly one tool prefix for $arch" >&2
    exit 1
fi
tool_prefix=${tools[0]%-ar}
for tool in ar ranlib install_name_tool strip; do
    test -x "$tool_prefix-$tool"
done
test -f "$qt_target/lib/cmake/Qt6/Qt6Config.cmake"
test -x "$qt_host/libexec/moc"
export MACOSX_DEPLOYMENT_TARGET="$target"
echo "Target $arch, minimum macOS $target, SDK $sysroot, compiler $compiler"
# Host moc does not apply the macOS-only framework include heuristic.
cmake -S "${OSXCROSS_SOURCE_DIR:-.}" -B "${OSXCROSS_BUILD_DIR:-build-osxcross-$arch}" -G Ninja \
    "-DCMAKE_TOOLCHAIN_FILE=$script_dir/toolchain.cmake" \
    "-DOSXCROSS_ARCH=$arch" \
    "-DOSXCROSS_DEPLOYMENT_TARGET=$target" \
    "-DOSXCROSS_SYSROOT=$sysroot" \
    "-DOSXCROSS_COMPILER=$compiler" \
    "-DOSXCROSS_TOOL_PREFIX=$tool_prefix" \
    "-DOSXCROSS_QT_TARGET=$qt_target" \
    "-DOSXCROSS_EXTRA_ROOTS=$extra_roots" \
    "-DCMAKE_PREFIX_PATH=$qt_target${extra_roots:+;$extra_roots}" \
    "-DQt6_DIR=$qt_target/lib/cmake/Qt6" \
    "-DQT_HOST_PATH=$qt_host" \
    "-DCMAKE_AUTOMOC_MOC_OPTIONS=-F$qt_target/lib;-I$qt_target/include" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache \
    -DCMAKE_OBJCXX_COMPILER_LAUNCHER=ccache \
    -DCMAKE_EXE_LINKER_FLAGS=-Wl,-headerpad_max_install_names \
    -DCMAKE_MODULE_LINKER_FLAGS=-Wl,-headerpad_max_install_names \
    -DCMAKE_SHARED_LINKER_FLAGS=-Wl,-headerpad_max_install_names \
    "$@"
