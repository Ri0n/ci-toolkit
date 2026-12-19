#!/usr/bin/env bash
set -euo pipefail
driver="$(cd "$(dirname "$0")/../../docker/android" && pwd)/configure.sh"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export ANDROID_QT_TARGET_ROOT="$root/target"
export QT_HOST_PATH="$root/host"
export ANDROID_SDK_ROOT="$root/sdk"
export ANDROID_NDK_ROOT="$root/ndk"
mkdir -p "$QT_HOST_PATH/libexec" "$ANDROID_SDK_ROOT" "$ANDROID_NDK_ROOT"
touch "$ANDROID_NDK_ROOT/source.properties" "$QT_HOST_PATH/libexec/moc"
chmod +x "$QT_HOST_PATH/libexec/moc"
for abi in arm64-v8a x86_64 x86 armeabi-v7a; do
    mkdir -p "$ANDROID_QT_TARGET_ROOT/$abi/bin"
    printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' > "$ANDROID_QT_TARGET_ROOT/$abi/bin/qt-cmake"
    chmod +x "$ANDROID_QT_TARGET_ROOT/$abi/bin/qt-cmake"
    bash "$driver" "$abi" 28 -DPROJECT_SETTING=ON > "$root/args"
    grep -Fx -- "-DANDROID_ABI=$abi" "$root/args"
    grep -Fx -- "-DANDROID_PLATFORM=android-28" "$root/args"
    grep -Fx -- "-DQT_HOST_PATH=$QT_HOST_PATH" "$root/args"
    grep -Fx -- "-DANDROID_NDK_ROOT=$ANDROID_NDK_ROOT" "$root/args"
    grep -Fx -- "build-android-$abi" "$root/args"
    grep -Fx -- "-DPROJECT_SETTING=ON" "$root/args"
done
if bash "$driver" invalid 28; then exit 1; fi
if bash "$driver" arm64-v8a invalid; then exit 1; fi
