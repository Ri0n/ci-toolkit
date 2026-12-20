#!/usr/bin/env bash
# Build one static QtKeychain SDK per installed Android Qt kit.
set -euo pipefail
version=0.17.0
commit=875f77d9f61bd97fd84cca47ce3bc71186dfbd09
api=28
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL --retry 5 --retry-all-errors \
    "https://github.com/frankosterfeld/qtkeychain/archive/$commit.tar.gz" -o "$work/source.tar.gz"
mkdir "$work/source"
tar -xzf "$work/source.tar.gz" --strip-components=1 -C "$work/source"
grep -F "set(QTKEYCHAIN_VERSION $version)" "$work/source/CMakeLists.txt"
# Do not regress to the old Android RSA KeyPairGeneratorSpec backend.
grep -F 'using android::security::keystore::KeyGenParameterSpec;' "$work/source/qtkeychain/keychain_android.cpp"
for abi in "$@"; do
    kit=$(realpath "/opt/qt-target/$abi")
    ANDROID_SOURCE_DIR="$work/source" ANDROID_BUILD_DIR="$work/build-$abi" \
        bash /opt/ci-toolkit/android/configure.sh "$abi" "$api" \
        -DCMAKE_INSTALL_PREFIX="$kit" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_INCLUDEDIR=include \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DBUILD_SHARED_LIBS=OFF -DBUILD_WITH_QT5=OFF \
        -DBUILD_TEST_APPLICATION=OFF -DBUILD_TRANSLATIONS=OFF -DBUILD_TESTING=OFF -DLIBSECRET_SUPPORT=OFF
    cmake --build "$work/build-$abi" --parallel "$(nproc)"
    cmake --install "$work/build-$abi"
    test -f "$kit/lib/libqt6keychain.a"
    test -f "$kit/include/qt6keychain/keychain.h"
    test -f "$kit/lib/cmake/Qt6Keychain/Qt6KeychainConfig.cmake"
    mkdir -p "$kit/share/ci-toolkit/qtkeychain"
    cp "$work/source/COPYING" "$kit/share/ci-toolkit/qtkeychain/COPYING"
    printf 'version=%s\ncommit=%s\nmin-api=%s\nabi=%s\n' "$version" "$commit" "$api" "$abi" \
        > "$kit/share/ci-toolkit/qtkeychain/sdk.txt"
done
