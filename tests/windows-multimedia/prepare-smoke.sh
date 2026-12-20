#!/usr/bin/env bash
# Build the decoder probe offline; stage only Qt/FFmpeg PE imports plus
# the required dynamically loaded platform and media plugins.
set -euo pipefail
image=$1
out=$2
root=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$out"
out=$(cd "$out" && pwd)
docker run --rm --network none --user "$(id -u):$(id -g)" -e HOME=/tmp \
    -e WINDOWS_SOURCE_DIR=/src/tests/windows-multimedia -e WINDOWS_BUILD_DIR=/tmp/smoke-build \
    -v "$root:/src:ro" -v "$out:/out" "$image" bash -euc '
        bash /opt/ci-toolkit/windows/configure.sh
        cmake --build "$WINDOWS_BUILD_DIR" --parallel 4
        qt="$WINDOWS_QT_TARGET"
        mkdir -p /out/plugins/platforms /out/plugins/multimedia
        cp "$WINDOWS_BUILD_DIR/ffmpeg_smoke.exe" /out/
        cp "$qt/plugins/platforms/qwindows.dll" /out/plugins/platforms/
        cp "$qt/plugins/multimedia/ffmpegmediaplugin.dll" /out/plugins/multimedia/
        # No native multimedia fallback in this probe: it must load FFmpeg.
        declare -A seen=()
        queue=(/out/ffmpeg_smoke.exe /out/plugins/platforms/qwindows.dll /out/plugins/multimedia/ffmpegmediaplugin.dll)
        while (( ${#queue[@]} )); do
            path=${queue[0]}
            queue=("${queue[@]:1}")
            while read -r name; do
                key=${name,,}
                if [[ ${seen[$key]+seen} ]]; then continue; fi
                seen[$key]=1
                dll="$qt/bin/$name"
                if [[ ! -f "$dll" ]]; then
                    dll=$(x86_64-w64-mingw32-g++-posix -print-file-name="$name")
                fi
                if [[ -f "$dll" ]]; then
                    cp "$dll" /out/
                    queue+=("/out/$name")
                fi
            done < <(x86_64-w64-mingw32-objdump -p "$path" | awk "/DLL Name:/ {print \$NF}")
        done
        printf "[Paths]\nPrefix=.\nPlugins=plugins\n" > /out/qt.conf
        for module in avcodec avformat avutil swscale swresample; do
            dlls=(/out/"$module"-*.dll)
            test -s "${dlls[0]}"
        done
    '
