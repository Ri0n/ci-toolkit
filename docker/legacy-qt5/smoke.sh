#!/usr/bin/env bash
set -euo pipefail
case "$MSYSTEM" in
    MINGW32) triple=i686-w64-mingw32; qt=5.15.16 ;;
    MINGW64) triple=x86_64-w64-mingw32; qt=5.15.19
        pacman -Q mingw-w64-x86_64-{libsrtp,libomemo-c,protobuf-c} ;;
    *) exit 1 ;;
esac
[[ $(gcc -dumpmachine) == "$triple" ]]
[[ $(pacman -Q "${MINGW_PACKAGE_PREFIX}-qt5-base") == "${MINGW_PACKAGE_PREFIX}-qt5-base $qt+"* ]]
pacman -Q "${MINGW_PACKAGE_PREFIX}"-{qt5-base,qt5-tools,qt5-multimedia,qt5-svg,qt5-winextras,usrsctp,hunspell}
for tool in cmake ninja ccache git python objdump zip unzip pkg-config; do
    command -v "$tool"
done
/ucrt64/bin/makensis.exe -VERSION
# Qt5 tools are sometimes suffixed in MSYS2.
test -f $MINGW_PREFIX/bin/windeployqt.exe || test -f $MINGW_PREFIX/bin/windeployqt-qt5.exe
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat > "$work/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.16)
project(legacy_toolchain_smoke LANGUAGES CXX)
set(CMAKE_AUTOMOC ON)
set(CMAKE_CXX_STANDARD 17)
find_package(Qt5 ${EXPECTED_QT_VERSION} EXACT REQUIRED COMPONENTS Core Gui Widgets Network Multimedia Svg Sql WinExtras Test)
find_package(OpenSSL REQUIRED)
add_executable(smoke main.cpp)
target_compile_definitions(smoke PRIVATE _WIN32_WINNT=0x0601 WINVER=0x0601)
target_link_libraries(smoke PRIVATE Qt5::Core Qt5::Widgets OpenSSL::Crypto)
enable_testing()
add_test(NAME runtime COMMAND smoke)
CMAKE
cat > "$work/main.cpp" <<'CPP'
#include <QCoreApplication>
#include <QObject>
#include <openssl/crypto.h>
#include <windows.h>
static_assert(_WIN32_WINNT == 0x0601 && WINVER == 0x0601);
class Probe : public QObject {
    Q_OBJECT
};
int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    Probe probe;

    return !OpenSSL_version_num();
}
#include "main.moc"
CPP
cmake -S "$work" -B "$work/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH="$MINGW_PREFIX" -DEXPECTED_QT_VERSION="$qt"
cmake --build "$work/build" --parallel 2
ctest --test-dir "$work/build" --output-on-failure --no-tests=error
