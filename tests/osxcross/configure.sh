#!/usr/bin/env bash
# Validate argument generation without downloading SDKs or running Docker.
set -euo pipefail
driver="$(cd "$(dirname "$0")/../../docker/osxcross" && pwd)/configure.sh"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export OSXCROSS_ROOT="$root/osxcross"
export OSXCROSS_QT_TARGET="$root/qt-target"
export OSXCROSS_QT_HOST="$root/qt-host"
export OSXCROSS_EXTRA_ROOTS="$root/dependency"
export OSXCROSS_QTKEYCHAIN_ROOT="$root/qtkeychain"
mkdir -p "$OSXCROSS_ROOT/bin" "$OSXCROSS_ROOT/SDK/MacOSX.test.sdk" \
    "$OSXCROSS_QT_TARGET/lib/cmake/Qt6" "$OSXCROSS_QT_HOST/libexec" "$root/bin"
touch "$OSXCROSS_QT_TARGET/lib/cmake/Qt6/Qt6Config.cmake" "$OSXCROSS_QT_HOST/libexec/moc"
for tool in o64-clang o64-clang++ oa64-clang oa64-clang++; do
    touch "$OSXCROSS_ROOT/bin/$tool"
done
for arch in x86_64 arm64; do
    for tool in ar ranlib install_name_tool strip; do
        touch "$OSXCROSS_ROOT/bin/$arch-apple-darwin-test-$tool"
    done
done
chmod +x "$OSXCROSS_ROOT"/bin/* "$OSXCROSS_QT_HOST/libexec/moc"
printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' > "$root/bin/cmake"
chmod +x "$root/bin/cmake"
export PATH="$root/bin:$PATH"
export OSXCROSS_BUILD_DIR="$root/build"
for arch in arm64 x86_64; do
    export OSXCROSS_BUILD_DIR="$root/build-$arch"
    mkdir -p "$OSXCROSS_QTKEYCHAIN_ROOT/$arch/lib/cmake/Qt6Keychain"
    touch "$OSXCROSS_QTKEYCHAIN_ROOT/$arch/lib/cmake/Qt6Keychain/Qt6KeychainConfig.cmake"
    (
        source "${driver%/*}/environment.sh"
        osxcross_environment "$arch" 14.4
        test "$OSXCROSS_HOST" = "$arch-apple-darwin-test"
        test "$AR" = "$OSXCROSS_ROOT/bin/$OSXCROSS_HOST-ar"
        test "$RANLIB" = "$OSXCROSS_ROOT/bin/$OSXCROSS_HOST-ranlib"
        test "$MACOSX_DEPLOYMENT_TARGET" = 14.4
        test "$CC_FOR_BUILD" = cc
    )
    bash "$driver" "$arch" 14.4 -DPROJECT_SETTING=ON > "$root/args"
    toolchain="$OSXCROSS_BUILD_DIR/ci-osxcross-toolchain.cmake"
    grep -Fx -- "-DCMAKE_TOOLCHAIN_FILE=$toolchain" "$root/args"
    grep -Fx -- "set(OSXCROSS_ARCH [==[$arch]==])" "$toolchain"
    grep -Fx -- "set(OSXCROSS_DEPLOYMENT_TARGET [==[14.4]==])" "$toolchain"
    grep -Fx -- "set(OSXCROSS_TOOL_PREFIX [==[$OSXCROSS_ROOT/bin/$arch-apple-darwin-test]==])" "$toolchain"
    grep -Fx -- "-DCMAKE_PREFIX_PATH=$OSXCROSS_QT_TARGET;$OSXCROSS_EXTRA_ROOTS;$OSXCROSS_QTKEYCHAIN_ROOT/$arch" "$root/args"
    grep -Fx -- "set(OSXCROSS_EXTRA_ROOTS [==[$OSXCROSS_EXTRA_ROOTS;$OSXCROSS_QTKEYCHAIN_ROOT/$arch]==])" "$toolchain"
    grep -Fx -- "-DPROJECT_SETTING=ON" "$root/args"
done
if bash "$driver" invalid 14.4; then exit 1; fi
if bash "$driver" arm64 invalid; then exit 1; fi
mkdir "$OSXCROSS_ROOT/SDK/MacOSX.other.sdk"
if bash "$driver" arm64 14.4; then exit 1; fi
OSXCROSS_BUILD_DIR="$root/explicit-sdk" OSXCROSS_SYSROOT="$OSXCROSS_ROOT/SDK/MacOSX.test.sdk" bash "$driver" arm64 14.4
