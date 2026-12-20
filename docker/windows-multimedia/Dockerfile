# Upgrade only Qt Multimedia in the already compiled, verified Windows SDK.
ARG BASE_IMAGE=ghcr.io/ri0n/ci-toolkit-windows-cross-qt6@sha256:64f6089f4c9d3dcc46c007e83d91333c0cabbcf27354a15f0bbb0a36b26d205d
FROM ${BASE_IMAGE} AS ffmpeg
ARG QT_VERSION=6.12.1
ARG QT_MULTIMEDIA_SHA256=5a125bc2bede8c6512296e0f3204a9922741fd144fcae7d4a66b3c007bb125e3
ARG FFMPEG_VERSION=9.0.3
ARG FFMPEG_SHA256=ca9648b3add91f598ae8fecdddc18d8e58adc210efff22fd14a3ed39664aa7da
ARG BUILD_JOBS=4
ENV WINDOWS_FFMPEG_ROOT=/opt/ffmpeg-windows
RUN apt-get update && apt-get install -y --no-install-recommends nasm gnupg \
    && rm -rf /var/lib/apt/lists/*
COPY build-ffmpeg.sh /opt/ci-toolkit/windows-multimedia/
RUN bash /opt/ci-toolkit/windows-multimedia/build-ffmpeg.sh "$FFMPEG_VERSION" "$FFMPEG_SHA256" "$BUILD_JOBS"
FROM ffmpeg AS multimedia
COPY build-multimedia.sh /opt/ci-toolkit/windows-multimedia/
RUN bash /opt/ci-toolkit/windows-multimedia/build-multimedia.sh "$QT_VERSION" "$QT_MULTIMEDIA_SHA256" "$BUILD_JOBS"
LABEL io.github.rion.ci-toolkit.windows-cross.multimedia-ffmpeg-version="${FFMPEG_VERSION}" \
      io.github.rion.ci-toolkit.windows-cross.multimedia-ffmpeg-sha256="${FFMPEG_SHA256}" \
      io.github.rion.ci-toolkit.windows-cross.multimedia-source-sha256="${QT_MULTIMEDIA_SHA256}"
