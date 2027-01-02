#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail
cd "$(dirname "$0")"
name=$1
case "$name" in
  qca) repo=psi-im/qca ;;
  qtkeychain) repo=frankosterfeld/qtkeychain ;;
  *) exit 2 ;;
esac
read -r version commit < "$name.lock"
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $commit =~ ^[0-9a-f]{40}$ ]]
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git -C "$work" init -q
git -C "$work" fetch --depth=1 "https://github.com/$repo.git" "$commit"
test "$(git -C "$work" rev-parse FETCH_HEAD)" = "$commit"
mkdir "$work/src"
git -C "$work" archive FETCH_HEAD | tar -C "$work/src" -xf -
prefix="$SDK/$name"
if [[ $name == qtkeychain ]]; then
    patch -d "$work/src" -p1 -F0 --batch < qtkeychain-static-android.patch
    options=(-DBUILD_WITH_QT5=OFF -DBUILD_TESTING=OFF -DBUILD_TEST_APPLICATION=OFF
        -DBUILD_TRANSLATIONS=OFF -DBUILD_QTQUICK_DEMO=OFF -DUSE_CREDENTIAL_STORE=ON)
else
    # Export the static provider alongside the core with its upstream link interface.
    plugin="$work/src/plugins/qca-android/CMakeLists.txt"
    grep -qx '  install(TARGETS qca-android' "$plugin"
    sed -i 's/^  install(TARGETS qca-android$/  set_target_properties(qca-android PROPERTIES EXPORT_NAME Android)\n  install(TARGETS qca-android EXPORT ${QCA_CONFIG_NAME_BASE}Targets/' "$plugin"
    options=(-DQCA_VERSION="v$version" -DQCA_INSTALL_IN_QT_PREFIX=OFF
        -DBUILD_WITH_QT6=ON -DBUILD_TESTS=OFF -DBUILD_TOOLS=OFF
        -DBUILD_PLUGINS=android -DLOAD_SHARED_PLUGINS=OFF -DWITH_android_PLUGIN=yes
        -DQCA_ANDROID_OPENSSL_FETCH=OFF -DDEVELOPER_MODE=OFF -DCMAKE_DISABLE_FIND_PACKAGE_Doxygen=TRUE)
    for provider in botan cyrus-sasl gcrypt gnupg logger nss ossl pkcs11 softstore wincrypto; do
        options+=("-DWITH_${provider}_PLUGIN=no")
    done
fi
"$SDK/bin/qt-cmake" -S "$work/src" -B "$work/build" -G Ninja \
    -DQT_HOST_PATH="$QT_ROOT_DIR" -DANDROID_STL=c++_static -DANDROID_PLATFORM=android-28 \
    -DCMAKE_BUILD_TYPE=Release '-DCMAKE_CXX_FLAGS_RELEASE=-DNDEBUG -Os -ffunction-sections -fdata-sections' \
    -DCMAKE_INSTALL_PREFIX="$prefix" -DCMAKE_INSTALL_LIBDIR=lib \
    -DBUILD_SHARED_LIBS=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON "${options[@]}"
cmake --build "$work/build" --parallel 4
cmake --install "$work/build"
echo "$commit" > "$prefix/${name^^}-SDK-COMMIT.txt"
"$QT_ROOT_DIR/libexec/moc" -v 2>&1 | sed -n 's/^moc \([0-9.]*\)$/\1/p' > "$prefix/QT-SDK-VERSION.txt"
grep -Fx 6.12.1 "$prefix/QT-SDK-VERSION.txt"
test -z "$(find "$prefix" -name '*.so')"
mkdir -p "$prefix/share/licenses"
find "$work/src" -maxdepth 1 -type f \( -iname 'copying*' -o -iname 'license*' \) -exec cp {} "$prefix/share/licenses/" \;
