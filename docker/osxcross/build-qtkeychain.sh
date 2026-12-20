#!/usr/bin/env bash
# Build architecture-specific static SDKs against the image's macOS Qt kit.
set -euo pipefail
version=0.14.3
commit=38ff50766c7e4ec490fecb2d9939b7cdc4b74b8e
target=14.4
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL --retry 5 --retry-all-errors \
    "https://github.com/frankosterfeld/qtkeychain/archive/$commit.tar.gz" -o "$work/source.tar.gz"
mkdir "$work/source"
tar -xzf "$work/source.tar.gz" --strip-components=1 -C "$work/source"
grep -F "set(QTKEYCHAIN_VERSION $version)" "$work/source/CMakeLists.txt"
for arch in arm64 x86_64; do
    prefix="/opt/qtkeychain/$arch"
    # Older ld64 cross-linkers cannot synthesize selector-specific ObjC stubs.
    # Use ordinary objc_msgSend calls instead; the macOS ABI is unchanged.
    OSXCROSS_SOURCE_DIR="$work/source" OSXCROSS_BUILD_DIR="$work/build-$arch" \
        bash /opt/ci-toolkit/osxcross/configure.sh "$arch" "$target" \
        -DCMAKE_INSTALL_PREFIX="$prefix" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_INCLUDEDIR=include \
        -DCMAKE_CXX_FLAGS=-fno-objc-msgsend-selector-stubs -DCMAKE_OBJCXX_FLAGS=-fno-objc-msgsend-selector-stubs \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_SHARED_LIBS=OFF -DBUILD_WITH_QT6=ON \
        -DBUILD_TEST_APPLICATION=OFF -DBUILD_TRANSLATIONS=OFF -DBUILD_TESTING=OFF -DLIBSECRET_SUPPORT=OFF
    cmake --build "$work/build-$arch" --parallel "$(nproc)"
    cmake --install "$work/build-$arch"
    test -f "$prefix/lib/libqt6keychain.a"
    test -f "$prefix/include/qt6keychain/keychain.h"
    test -f "$prefix/lib/cmake/Qt6Keychain/Qt6KeychainConfig.cmake"
    mkdir -p "$prefix/share/ci-toolkit/qtkeychain"
    cp "$work/source/COPYING" "$prefix/share/ci-toolkit/qtkeychain/COPYING"
    printf 'version=%s\ncommit=%s\nmin-macos=%s\narch=%s\n' "$version" "$commit" "$target" "$arch" \
        > "$prefix/share/ci-toolkit/qtkeychain/sdk.txt"
done
