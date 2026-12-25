#!/usr/bin/env bash
# Exercise the exact image that consumers will use, on both target architectures.
set -euo pipefail
: "${IMAGE:?Set IMAGE to the loaded osxcross image}"
case "${1:-}" in
    core)
        docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
          -e OSXCROSS_SOURCE_DIR=/src/tests/osxcross \
          -v "$PWD:/src" -w /src "$IMAGE" bash -euc '
            for arch in arm64 x86_64; do
              (
                source /opt/ci-toolkit/osxcross/environment.sh
                osxcross_environment "$arch" 14.4
                echo "int sample(void) { return 0; }" | "$CC" -x c -c -o sample.o -
                "$AR" rcs sample.a sample.o
                "$RANLIB" sample.a
                "$NM" sample.a | grep _sample
                python3 /opt/ci-toolkit/osxcross/macos_macho.py "$arch" 14.4 sample.o
                rm sample.a sample.o
              )
              bash /opt/ci-toolkit/osxcross/configure.sh "$arch" 14.4
              cmake --build "build-osxcross-$arch" --parallel 4
              cmake --install "build-osxcross-$arch" --prefix "/src/stage-$arch"
              python3 /opt/ci-toolkit/osxcross/macos_macho.py "$arch" 14.4 \
                "stage-$arch/bin/consumer" "stage-$arch/lib/libsmoke.dylib" \
                "stage-$arch/lib/libnested.dylib"
            done
          '
        ;;
    bundle)
        docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
          -v "$PWD:/src" -w /src "$IMAGE" bash -euc '
            for arch in arm64 x86_64; do
              export OSXCROSS_SOURCE_DIR=/src/tests/osxcross/bundle
              export OSXCROSS_BUILD_DIR=/src/build-bundle-$arch
              bash /opt/ci-toolkit/osxcross/configure.sh "$arch" 14.4
              cmake --build "$OSXCROSS_BUILD_DIR" --parallel 4
              cmake --install "$OSXCROSS_BUILD_DIR" --prefix "/src/bundle-$arch"
              install_name_tool=$(sed -n "s/^CMAKE_INSTALL_NAME_TOOL:FILEPATH=//p" "$OSXCROSS_BUILD_DIR/CMakeCache.txt")
              app="/src/bundle-$arch/Smoke.app"
              args=("$app" /opt/qt-target/current "$arch" 14.4 "$install_name_tool"
                    --sqlite --qt-host /opt/qt-host/current --qml-root "$OSXCROSS_SOURCE_DIR"
                    --qml-module QtQuick.Controls)
              python3 /opt/ci-toolkit/osxcross/deploy.py "${args[@]}"
              rcodesign sign "$app"
              python3 /opt/ci-toolkit/osxcross/deploy.py "${args[@]}" --verify-only
            done
          '
        ;;
    *) echo "Expected core or bundle" >&2; exit 2 ;;
esac
