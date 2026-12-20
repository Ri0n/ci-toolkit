#!/usr/bin/env bash
# Build the single Qt module against the already installed target/host SDK.
set -euo pipefail
version=$1
sha=$2
jobs=$3
qt=${WINDOWS_QT_TARGET:?}
host=${QT_HOST_PATH:?}
ffmpeg=${WINDOWS_FFMPEG_ROOT:?}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$sha" =~ ^[0-9a-f]{64}$ ]]
"$host/libexec/moc" -v 2>&1 | grep -Fx "moc $version"
test -f "$qt/lib/cmake/Qt6BuildInternals/Qt6BuildInternalsConfig.cmake"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
# Prove that the overlay does not replace or rebuild the foundational modules.
sha256sum "$qt/bin/Qt6Core.dll" "$qt/bin/Qt6Gui.dll" \
    "$qt/bin/Qt6Widgets.dll" "$qt/bin/Qt6WebSockets.dll" "$qt/bin/Qt6Qml.dll" > original.sha256
archive="qtmultimedia-everywhere-src-$version.tar.xz"
base="https://download.qt.io/official_releases/qt/${version%.*}/$version/submodules/$archive"
curl -fsSL --retry 3 "$base" -o "$archive"
echo "$sha  $archive" | sha256sum -c -
mkdir src build
tar -xJf "$archive" -C src --strip-components=1
# Qt's Windows FFmpeg plugin uses the MSVC spelling Dwmapi. Windows
# accepts either case, but the Linux MinGW linker needs libdwmapi.a.
plugin_cmake="$work/src/src/plugins/multimedia/ffmpeg/CMakeLists.txt"
test -f "$(x86_64-w64-mingw32-g++-posix -print-file-name=libdwmapi.a)"
sed -i 's/^\([[:space:]]*\)Dwmapi\([[:space:]]*\)$/\1dwmapi\2/' "$plugin_cmake"
grep -Eq '^[[:space:]]*dwmapi[[:space:]]*$' "$plugin_cmake"
export WINDOWS_SOURCE_DIR="$work/src" WINDOWS_BUILD_DIR="$work/build" WINDOWS_EXTRA_ROOTS="$ffmpeg"
# The installed target Qt already provides BuildInternals and matches the Linux
# host tools. CMake configures only the extracted module, not the Qt superbuild.
bash /opt/ci-toolkit/windows/configure.sh \
    -DCMAKE_INSTALL_PREFIX="$qt" \
    -DQT_BUILD_TESTS=OFF -DQT_BUILD_EXAMPLES=OFF \
    -DFEATURE_ffmpeg=ON -DFFMPEG_DIR="$ffmpeg" \
    -DQT_DEPLOY_FFMPEG=ON -DQT_DEFAULT_MEDIA_BACKEND=ffmpeg
cmake --build "$work/build" --parallel "$jobs"
cmake --install "$work/build"
sha256sum -c original.sha256
# Keep the redistributable DLLs together with Qt. This also covers any
# transitive FFmpeg import not copied by Qt's module install rules.
cp "$ffmpeg/bin/"*.dll "$qt/bin/"
mkdir -p "$qt/share/licenses/ffmpeg"
cp "$ffmpeg/share/licenses/ffmpeg/"* "$qt/share/licenses/ffmpeg/"
printf '%s\n%s  %s\n' "$base" "$sha" "$archive" > "$qt/share/licenses/ffmpeg/QtMultimedia-source.txt"
plugin="$qt/plugins/multimedia/ffmpegmediaplugin.dll"
test -s "$plugin"
x86_64-w64-mingw32-objdump -f "$plugin" | grep -F 'file format pei-x86-64'
# Verify that the plugin actually links shared FFmpeg and all required DLLs
# are present in the SDK (rather than accepting fallback to Media Foundation).
x86_64-w64-mingw32-objdump -p "$plugin" > plugin-imports.txt
for module in avcodec avformat avutil swscale swresample; do
    name=$(awk -v module="$module" 'tolower($0) ~ "dll name: (lib)?" module "-[0-9]+\\.dll" {print $NF; exit}' plugin-imports.txt)
    test -n "$name"
    test -s "$qt/bin/$name"
    echo "FFmpeg backend imports $name"
done
rm -rf /root/.cache/ccache
