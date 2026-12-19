#!/usr/bin/env bash
set -euo pipefail
driver="$(cd "$(dirname "$0")/../../docker/windows" && pwd)/configure.sh"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export WINDOWS_QT_TARGET="$root/target"
export QT_HOST_PATH="$root/host"
export WINDOWS_EXTRA_ROOTS="$root/dependency;$root/other"
export WINDOWS_BUILD_DIR="$root/build"
mkdir -p "$WINDOWS_QT_TARGET/lib/cmake/Qt6" "$QT_HOST_PATH/libexec" "$root/bin"
touch "$WINDOWS_QT_TARGET/lib/cmake/Qt6/Qt6Config.cmake" "$QT_HOST_PATH/libexec/moc"
chmod +x "$QT_HOST_PATH/libexec/moc"
printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' > "$root/bin/cmake"
chmod +x "$root/bin/cmake"
export PATH="$root/bin:$PATH"
bash "$driver" -DPROJECT_SETTING=ON > "$root/args"
toolchain="$WINDOWS_BUILD_DIR/ci-windows-toolchain.cmake"
grep -Fx -- "-DCMAKE_TOOLCHAIN_FILE=$toolchain" "$root/args"
grep -Fx -- "-DQT_HOST_PATH=$QT_HOST_PATH" "$root/args"
grep -Fx -- "-DCMAKE_PREFIX_PATH=$WINDOWS_QT_TARGET;$WINDOWS_EXTRA_ROOTS" "$root/args"
grep -Fx -- "-DPROJECT_SETTING=ON" "$root/args"
grep -Fx -- "set(WINDOWS_QT_TARGET [==[$WINDOWS_QT_TARGET]==])" "$toolchain"
grep -Fx -- "set(WINDOWS_EXTRA_ROOTS [==[$WINDOWS_EXTRA_ROOTS]==])" "$toolchain"
if WINDOWS_QT_TARGET="$root/nonexistent" bash "$driver"; then exit 1; fi
