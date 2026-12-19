#!/usr/bin/env bash
# Configure a CMake project for one Android ABI. The caller owns build flags.
set -euo pipefail
if (( $# < 2 )); then
    echo "Usage: $0 ABI MIN_API [CMake arguments...]" >&2
    exit 2
fi
abi=$1
api=$2
shift 2
case "$abi" in arm64-v8a|armeabi-v7a|x86_64|x86) ;; *) echo "Unsupported Android ABI: $abi" >&2; exit 2 ;; esac
[[ "$api" =~ ^[0-9]+$ ]] || { echo "Invalid Android API: $api" >&2; exit 2; }
qt_target="${ANDROID_QT_TARGET_ROOT:-/opt/qt-target}/$abi"
qt_host=${QT_HOST_PATH:-/opt/qt-host/current}
test -x "$qt_target/bin/qt-cmake"
test -x "$qt_host/libexec/moc"
test -d "${ANDROID_SDK_ROOT:?ANDROID_SDK_ROOT is required}"
test -f "${ANDROID_NDK_ROOT:?ANDROID_NDK_ROOT is required}/source.properties"
# qt-cmake resolves its adjacent toolchain; use the real kit directory.
qt_target=$(cd "$qt_target" && pwd -P)
exec "$qt_target/bin/qt-cmake" -S "${ANDROID_SOURCE_DIR:-.}" -B "${ANDROID_BUILD_DIR:-build-android-$abi}" -G Ninja \
    "-DQT_HOST_PATH=$qt_host" "-DANDROID_PLATFORM=android-$api" \
    "-DANDROID_ABI=$abi" "-DANDROID_SDK_ROOT=$ANDROID_SDK_ROOT" "-DANDROID_NDK_ROOT=$ANDROID_NDK_ROOT" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache \
    "$@"
