FROM ubuntu:26.04
ARG QT_VERSION=6.12.1
ARG QT_SOURCE_SHA256=cedb7a6dd4aec5d1c9d03df46028a523c9a274869528a6f3041667f47d14966f
ARG QT_SUBMODULES=qtbase,qtdeclarative,qtshadertools,qtsvg,qtwebsockets,qtmultimedia,qttools,qt5compat,qtimageformats
# Qt Multimedia's optional Quick3D dependency can expand the target module graph.
# Install the matching host tools as well, notably balsam.
ARG QT_HOST_MODULES="qtshadertools qtwebsockets qtmultimedia qt5compat qtimageformats qtquick3d qtquicktimeline"
ARG QT_BUILD_JOBS=4
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git file xz-utils cmake ninja-build make g++ \
    ccache extra-cmake-modules python3 python3-venv pkg-config perl bison flex gperf \
    gcc-mingw-w64-x86-64-posix g++-mingw-w64-x86-64-posix binutils-mingw-w64-x86-64 \
    nsis zip unzip libgl1 libegl1 libxkbcommon0 libdbus-1-3 libfontconfig1 \
    libfreetype6 libglib2.0-0t64 \
    && rm -rf /var/lib/apt/lists/*
ENV PATH=/opt/aqt/bin:$PATH
RUN python3 -m venv /opt/aqt \
    && pip install --no-cache-dir 'git+https://github.com/miurahr/aqtinstall.git@8c3695d4a4e1ceabf6a74dc6c79681656dc6b74b'
RUN set -eu; set -f; set -- $QT_HOST_MODULES; \
    if [ "$#" -gt 0 ]; then set -- -m "$@"; fi; \
    aqt install-qt linux desktop "$QT_VERSION" linux_gcc_64 -O /opt/qt-host "$@"; \
    host=$(find "/opt/qt-host/$QT_VERSION" -type f -path '*/libexec/moc' -print -quit); \
    test -n "$host"; ln -s "${host%/libexec/moc}" /opt/qt-host/current; \
    /opt/qt-host/current/libexec/moc -v
ENV QT_HOST_PATH=/opt/qt-host/current
ENV WINDOWS_QT_TARGET=/opt/qt-target/current
COPY toolchain.cmake configure.sh /opt/ci-toolkit/windows/
# ActiveQt's idc is a Windows host tool, unavailable in the Linux host SDK.
# Exclude that optional Qt Tools dependency from this cross-compiled SDK.
# The Qt archive checksum comes from the official release mirrorlist and must
# be updated together with QT_VERSION. All products use the same target SDK.
RUN set -eux; \
    series="${QT_VERSION%.*}"; \
    curl -fsSL --retry 3 "https://download.qt.io/official_releases/qt/$series/$QT_VERSION/single/qt-everywhere-src-$QT_VERSION.tar.xz" -o /tmp/qt.tar.xz; \
    echo "$QT_SOURCE_SHA256  /tmp/qt.tar.xz" | sha256sum -c -; \
    mkdir /tmp/qt-src /tmp/qt-build; \
    tar -xJf /tmp/qt.tar.xz -C /tmp/qt-src --strip-components=1; \
    rm /tmp/qt.tar.xz; \
    cd /tmp/qt-build; \
    /tmp/qt-src/configure -opensource -confirm-license -release \
        -prefix "$WINDOWS_QT_TARGET" -qt-host-path "$QT_HOST_PATH" \
        -xplatform win32-g++ -nomake tests -nomake examples \
        -skip qtactiveqt -submodules "$QT_SUBMODULES" -- \
        -DCMAKE_TOOLCHAIN_FILE=/opt/ci-toolkit/windows/toolchain.cmake \
        -DQT_FEATURE_ffmpeg=OFF; \
    cmake --build . --parallel "$QT_BUILD_JOBS"; \
    cmake --install .; \
    test -f "$WINDOWS_QT_TARGET/lib/cmake/Qt6/Qt6Config.cmake"; \
    test -f "$WINDOWS_QT_TARGET/bin/Qt6Core.dll"; \
    x86_64-w64-mingw32-objdump -f "$WINDOWS_QT_TARGET/bin/Qt6Core.dll"; \
    cd /; rm -rf /tmp/qt-src /tmp/qt-build
