FROM ubuntu:26.04
ARG QT_VERSION=6.12.1
ARG QT_MODULES="qtwebsockets qtmultimedia"
ARG ANDROID_ABIS="arm64-v8a x86_64 x86"
ARG ANDROID_NDK_VERSION=27.2.12479018
ARG ANDROID_SDK_PACKAGES="platforms;android-35 platforms;android-36 build-tools;35.0.0 build-tools;36.0.0 platform-tools"
ARG ACCEPT_ANDROID_SDK_LICENSES=no
ARG CMAKE_VERSION=""
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git file unzip zip xz-utils cmake ninja-build make g++ \
    ccache extra-cmake-modules python3 python3-venv openjdk-17-jdk-headless \
    libgl1 libegl1 libxkbcommon0 libdbus-1-3 libfontconfig1 libfreetype6 libglib2.0-0t64 \
    && rm -rf /var/lib/apt/lists/*
RUN if [ -n "$CMAKE_VERSION" ]; then \
      python3 -m venv /opt/cmake && /opt/cmake/bin/pip install --no-cache-dir "cmake==$CMAKE_VERSION" \
      && /opt/cmake/bin/cmake --version; \
    fi
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV ANDROID_HOME=/opt/android-sdk
ENV ANDROID_SDK_ROOT=/opt/android-sdk
ENV ANDROID_NDK_ROOT=/opt/android-sdk/ndk/${ANDROID_NDK_VERSION}
ENV ANDROID_NDK_HOME=${ANDROID_NDK_ROOT}
ENV PATH=/opt/cmake/bin:${JAVA_HOME}/bin:${ANDROID_HOME}/cmdline-tools/latest/bin:${ANDROID_HOME}/platform-tools:/opt/aqt/bin:$PATH
# Android SDK Command-line Tools 12.0 (11076708), Linux x86_64.
RUN test "$ACCEPT_ANDROID_SDK_LICENSES" = yes \
    && curl -fsSL --retry 3 https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -o /tmp/sdk.zip \
    && echo '2d2d50857e4eb553af5a6dc3ad507a17adf43d115264b1afc116f95c92e5e258  /tmp/sdk.zip' | sha256sum -c - \
    && mkdir -p "$ANDROID_HOME/cmdline-tools" \
    && unzip -q /tmp/sdk.zip -d /tmp/sdk-tools \
    && mv /tmp/sdk-tools/cmdline-tools "$ANDROID_HOME/cmdline-tools/latest" \
    && rm -rf /tmp/sdk.zip /tmp/sdk-tools \
    && yes | sdkmanager --sdk_root="$ANDROID_HOME" --licenses >/dev/null
RUN set -f; sdkmanager --sdk_root="$ANDROID_HOME" "ndk;$ANDROID_NDK_VERSION" $ANDROID_SDK_PACKAGES \
    && test -x "$ANDROID_NDK_ROOT/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-readelf" \
    && chmod -R a+rX "$ANDROID_HOME"
RUN python3 -m venv /opt/aqt \
    && pip install --no-cache-dir 'git+https://github.com/miurahr/aqtinstall.git@8c3695d4a4e1ceabf6a74dc6c79681656dc6b74b'
# Keep host and all target kits at a common root (also supports Qt multi-ABI builds).
RUN set -eu; set -f; set -- $QT_MODULES; \
    if [ "$#" -gt 0 ]; then set -- -m "$@"; fi; \
    aqt install-qt linux desktop "$QT_VERSION" linux_gcc_64 -O /opt/qt "$@"; \
    host=$(find "/opt/qt/$QT_VERSION" -type f -path '*/libexec/moc' -print -quit); \
    test -n "$host"; mkdir -p /opt/qt-host /opt/qt-target; \
    ln -s "${host%/libexec/moc}" /opt/qt-host/current; \
    for abi in $ANDROID_ABIS; do \
        case "$abi" in \
            arm64-v8a) kit=android_arm64_v8a ;; \
            armeabi-v7a) kit=android_armv7 ;; \
            x86_64) kit=android_x86_64 ;; \
            x86) kit=android_x86 ;; \
            *) echo "Unsupported Android ABI: $abi" >&2; exit 2 ;; \
        esac; \
        aqt install-qt linux android "$QT_VERSION" "$kit" -O /opt/qt "$@"; \
        test -x "/opt/qt/$QT_VERSION/$kit/bin/qt-cmake"; \
        ln -s "/opt/qt/$QT_VERSION/$kit" "/opt/qt-target/$abi"; \
    done; \
    /opt/qt-host/current/libexec/moc -v; java -version
ENV QT_HOST_PATH=/opt/qt-host/current
COPY configure.sh /opt/ci-toolkit/android/configure.sh
COPY build-qtkeychain.sh /opt/ci-toolkit/android/build-qtkeychain.sh
RUN set -f; bash /opt/ci-toolkit/android/build-qtkeychain.sh $ANDROID_ABIS
