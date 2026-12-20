#!/usr/bin/env bash
# Cross-build LGPL shared FFmpeg libraries; do not use host Linux libraries.
set -euo pipefail
version=$1
sha=$2
jobs=$3
prefix=${WINDOWS_FFMPEG_ROOT:?}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$sha" =~ ^[0-9a-f]{64}$ ]]
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
archive="ffmpeg-$version.tar.xz"
base="https://ffmpeg.org/releases/$archive"
curl -fsSL --retry 3 "$base" -o "$archive"
echo "$sha  $archive" | sha256sum -c -
curl -fsSL --retry 3 "$base.asc" -o "$archive.asc"
curl -fsSL --retry 3 https://ffmpeg.org/ffmpeg-devel.asc -o signing-key.asc
export GNUPGHOME="$work/gnupg"
mkdir -m 700 "$GNUPGHOME"
gpg --batch --import signing-key.asc
# Pin the upstream release signing key as well as the archive hash.
gpg --batch --status-fd 1 --verify "$archive.asc" "$archive" |
    grep -F '[GNUPG:] VALIDSIG FCF986EA15E6E293A5644F10B4322F04D67658D8 '
tar -xJf "$archive"
cd "ffmpeg-$version"
# No host-dependent autodetection or non-LGPL external codecs. Windows
# hardware acceleration and Schannel TLS are provided by system APIs.
export PKG_CONFIG_PATH="" PKG_CONFIG_LIBDIR=/usr/x86_64-w64-mingw32/lib/pkgconfig
./configure \
    --prefix="$prefix" --arch=x86_64 --target-os=mingw32 \
    --cross-prefix=x86_64-w64-mingw32- --enable-cross-compile \
    --cc=x86_64-w64-mingw32-gcc-posix --cxx=x86_64-w64-mingw32-g++-posix \
    --enable-shared --disable-static --disable-programs --disable-doc \
    --disable-autodetect --disable-gpl --disable-nonfree --disable-version3 \
    --enable-network --enable-schannel --enable-d3d11va --enable-dxva2 \
    --enable-mediafoundation
make -j"$jobs"
make install
mkdir -p "$prefix/share/licenses/ffmpeg" "$prefix/share/sources"
cp COPYING.LGPLv2.1 LICENSE.md "$prefix/share/licenses/ffmpeg/"
cp "$work/$archive" "$prefix/share/sources/"
printf '%s\n%s  %s\n' "$base" "$sha" "$archive" > "$prefix/share/licenses/ffmpeg/SOURCE.txt"
# Retain the configure command for identifying the redistributed build.
cp ffbuild/config.log "$prefix/share/licenses/ffmpeg/build-config.log"
for module in avcodec avformat avutil swscale swresample; do
    test -f "$prefix/lib/lib${module}.dll.a"
    dlls=("$prefix/bin/$module-"*.dll)
    test -f "${dlls[0]}"
    x86_64-w64-mingw32-objdump -f "${dlls[0]}" | grep -F 'file format pei-x86-64'
done
