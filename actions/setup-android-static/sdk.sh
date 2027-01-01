#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Build the Android target SDK. Host tools stay on the build machine.
set -euo pipefail
: "${ANDROID_NDK_ROOT:?}" "${ANDROID_SDK_ROOT:?}" "${QT_ROOT_DIR:?}"
prefix=$(realpath -m "${1:?SDK output directory}")
mkdir -p "$prefix"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export PATH="$ANDROID_NDK_ROOT/toolchains/llvm/prebuilt/linux-x86_64/bin:$PATH"
fetch() {
    git init -q "$1"
    git -C "$1" remote add origin "https://github.com/$2.git"
    git -C "$1" fetch --depth=1 origin "$3"
    git -C "$1" checkout -q --detach FETCH_HEAD
    test "$(git -C "$1" rev-parse HEAD)" = "$3"
}

# OpenSSL 3.5.10, FFmpeg 8.0.2 and Qt 6.12.1 (including pinned submodules).
fetch openssl openssl/openssl 938b2b47eb2a7c2d12fd0f23aa14b560249883ca
fetch ffmpeg FFmpeg/FFmpeg 1c28c14f778a167936fe5e026e07b17223db39e5
fetch qt qt/qt5 88bc9efbe213208113439d7cb3e119469784f363
git -C qt submodule update --init --depth=1 --jobs=4 qtbase qtshadertools qtdeclarative qtsvg qtwebsockets qtmultimedia
# Qt assumes multiple DSOs share one libc++. The single-DSO build links
# exactly one libc++ at the final application link. Keep the guard for shared kits.
platform=qt/qtbase/cmake/QtPlatformAndroid.cmake
grep -Fxq 'if(NOT ANDROID_STL STREQUAL c++_shared)' "$platform"
sed -i 's/^if(NOT ANDROID_STL STREQUAL c++_shared)$/if(NOT ANDROID_STL STREQUAL c++_shared AND (BUILD_SHARED_LIBS OR NOT ANDROID_STL STREQUAL c++_static))/' "$platform"
# Match the installed API used by the normal Android job.
find qt -name build.gradle -exec sed -i "s/compileSdk') ?: '37'/compileSdk') ?: '36'/g" {} +
flags="-Os -fPIC -ffunction-sections -fdata-sections"
(
    cd openssl
    ./Configure android-arm64 -D__ANDROID_API__=28 no-shared no-module no-tests \
        --prefix="$prefix" --libdir=lib $flags
    make -j4 build_libs
    make install_dev
)
(
    cd ffmpeg
    # Playback via files or a caller-owned AVIOContext. Preserve voice recording.
    ./configure --target-os=android --arch=aarch64 --enable-cross-compile \
        --cc=aarch64-linux-android28-clang --cxx=aarch64-linux-android28-clang++ \
        --ar=llvm-ar --nm=llvm-nm --ranlib=llvm-ranlib --strip=llvm-strip \
        --enable-pic --enable-static --disable-shared --disable-programs --disable-doc \
        --disable-debug --disable-autodetect --disable-avdevice \
        --disable-network --disable-avfilter --disable-everything --enable-protocol=file \
        --enable-demuxer=mov,matroska,ogg,wav,flac,mp3,aac,avi,mpegts,mpegps,asf,flv,amr,ac3,eac3,aiff,caf,ape,h264,hevc,webvtt,srt,ass \
        --enable-decoder=h264,hevc,mpeg4,mpeg2video,mpeg1video,h263,vp8,vp9,av1,mjpeg,png,webp,gif,bmp,wmv3,vc1,flv \
        --enable-decoder=h264_mediacodec,hevc_mediacodec,mpeg4_mediacodec,vp8_mediacodec,vp9_mediacodec,av1_mediacodec \
        --enable-decoder=aac,aac_latm,alac,mp3,mp3float,mp2,opus,vorbis,flac,amrnb,amrwb,ac3,eac3,wmav1,wmav2,ape,'pcm_*' \
        --enable-decoder=ass,ssa,subrip,webvtt,movtext,text \
        --enable-parsers --enable-bsf=aac_adtstoasc,h264_mp4toannexb,hevc_mp4toannexb,extract_extradata,vp9_superframe \
        --enable-encoder=aac,opus,vorbis --enable-muxer=ipod,mp4,mov,ogg,opus \
        --enable-jni --enable-mediacodec --enable-small --extra-cflags="$flags" --prefix="$prefix"
    grep -Fx '#define CONFIG_NETWORK 0' config.h
    test "$(grep -E '^#define CONFIG_.*_PROTOCOL 1$' config_components.h)" = '#define CONFIG_FILE_PROTOCOL 1'
    for feature in MOV_DEMUXER MATROSKA_DEMUXER H264_DECODER H264_MEDIACODEC_DECODER AAC_DECODER AAC_ENCODER IPOD_MUXER; do
        grep -Fx "#define CONFIG_$feature 1" config_components.h
    done
    if grep -E '^#define CONFIG_(RTP|RTSP|SDP|HLS|DASH)_(DE)?MUXER 1$' config_components.h; then exit 1; fi
    make -j4
    make install
)
mkdir build && cd build
../qt/configure -release -static -prefix "$prefix" -qt-host-path "$QT_ROOT_DIR" \
    -android-sdk "$ANDROID_SDK_ROOT" -android-ndk "$ANDROID_NDK_ROOT" \
    -android-abis arm64-v8a -android-ndk-platform android-28 \
    -nomake tests -nomake examples -no-widgets -opengl es2 \
    -openssl-linked -no-feature-quickcontrols2-fusion -no-feature-quickcontrols2-fluentwinui3 \
    -no-feature-quickcontrols2-imagine \
    -no-feature-quickcontrols2-universal -no-feature-quickcontrols2-stylekit \
    -- -DQT_ALLOW_DOWNLOAD=ON -DANDROID_STL=c++_static -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
    -DCMAKE_C_FLAGS_RELEASE="$flags -DNDEBUG" -DCMAKE_CXX_FLAGS_RELEASE="$flags -DNDEBUG" \
    -DOPENSSL_ROOT_DIR="$prefix" -DOPENSSL_USE_STATIC_LIBS=ON \
    -DFFMPEG_DIR="$prefix" -DFEATURE_ffmpeg=ON -DQT_DEPLOY_FFMPEG=OFF
cmake --build . --parallel 4
cmake --install .
for name in Qt6Core Qt6Gui Qt6Qml Qt6Quick Qt6Multimedia Qt6WebSockets Qt6Svg Qt6Sql crypto ssl avcodec avformat; do
    compgen -G "$prefix/lib/lib$name*.a" >/dev/null || { echo "Missing static $name"; exit 1; }
done
find "$prefix" -name '*.so' -print > shared.txt
if test -s shared.txt; then cat shared.txt; exit 1; fi
