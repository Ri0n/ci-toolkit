# CI toolkit

Shared GitHub Actions infrastructure for Psi, QCA, Iris, MatterLeast, AnyKeep and other projects.

Keep dependency locks, product build flags, application version codes and release policies in each consuming repository. Pin actions to a reviewed commit SHA (or an immutable release tag). The workflows here have their own tests.

## Versioned checkout

```yaml
steps:
  - uses: Ri0n/ci-toolkit/actions/checkout-source@main
    id: source
    with:
      mainline: master
  - run: cat .version
```

Use `actions/prepare-version` instead after your own checkout. Both resolve an explicit `version`, an existing `.version`, or a version from Git history, in that order. The source is the PR head by default for a PR; explicitly supplying `ref` to checkout-source counts the checked-out revision. The mainline defaults to the calling repository's default branch. A release tag `vX.Y` resets the first-parent mainline counter; the release itself is `X.Y`, subsequent commits are `X.Y.N`. Branches at the same mainline point intentionally share a version; do not use it as a unique build ID.

The resolver fetches commit metadata in a separate temporary bare repository with `--filter=tree:0`, leaving the shallow build checkout untouched. It expects readable Git history (the intended consumers are public repositories); private sources may need separate authentication. No Android versionCode or release publishing is performed here.

The example uses `@main` for development only. Pin production integrations before adoption.

## Prebuilt QtKeychain SDKs

Android images contain static QtKeychain 0.17.0 (commit `875f77d9f61bd97fd84cca47ce3bc71186dfbd09`, modern Android Keystore backend) in every installed target Qt kit, built for API 28. macOS images contain static QtKeychain 0.14.3 (commit `38ff50766c7e4ec490fecb2d9939b7cdc4b74b8e`) for macOS 14.4 at `/opt/qtkeychain/arm64` and `/opt/qtkeychain/x86_64`; the macOS configure driver selects the matching architecture automatically. Both expose `Qt6Keychain::Qt6Keychain` via `find_package(Qt6Keychain CONFIG REQUIRED)`. SDK metadata and license are in `share/ci-toolkit/qtkeychain` in each install prefix. They are built with the image's exact Qt and compiler, not copied from a different toolchain. Target link tests run in both smoke workflows.

## Static Android Qt (experimental)

Use `actions/setup-android-static` on ubuntu-24.04. Pin the toolkit to a reviewed SHA.
It installs Qt 6.12.1 host tools and NDK r27c. Outputs are `root` (ARM64 target
prefix, API 28), `ndk` and `key`. See the static Android workflow for the
qt-cmake invocation. Link the generated AndroidJni.cpp exactly once and use
c++_static. Import Basic or Material explicitly in QML. The kit includes both.

FFmpeg 8.0.2 is limited to local files and application-provided IO. The codec
and format allowlists live in sdk.sh. AAC/M4A and Ogg audio encoding remain
available for voice notes. No FFmpeg network protocols or video encoders.
For packaging, strip the single library to BUILD/application.so and run
`python3 "$SDK/package.py" "$SDK" BUILD OUTPUT BUILD_TOOLS_VERSION RELATIVE_TARGET_DIR`.
Pass the target directory relative to BUILD, containing one deployment JSON.
The application supplies package metadata, permissions and signing.

Source builds reuse the repository's cache of pristine archives. To share a
tested kit across repositories, the owner can authorize publication from main
in **Static Android Qt** after reviewing redistribution terms. The resulting
GHCR image contains only the target SDK. Pass its immutable digest reference as
`image-ref`, using the same action commit. Authenticate first if private.
The action checks the recipe and extracts the SDK without executing the image.

## Android cross-compilation

The `android-qt6` image contains Linux-host Qt tools, Qt Android kits for arm64-v8a, x86_64 and x86, JDK 17, SDK platforms/build-tools, NDK r27c, CMake, Ninja and ccache. The Qt version, modules, NDK revision, SDK packages and ABI list are build arguments; the caller owns the application minimum API, Gradle wrapper, dependency locks and signing keys.

Build it directly in any Docker-compatible Linux x86_64 CI (accept the Android SDK license before setting the build argument):

```sh
docker build -t android-qt6:6.12.1 \
  --build-arg ACCEPT_ANDROID_SDK_LICENSES=yes \
  --build-arg QT_VERSION=6.12.1 docker/android
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
  -v "$PWD:/src" -w /src android-qt6:6.12.1 \
  bash -euc '
    bash /opt/ci-toolkit/android/configure.sh arm64-v8a 28
    cmake --build build-android-arm64-v8a --parallel 4
  '
```

Or use the `actions/setup-android` composite action with `qt-version` and `accept-sdk-licenses: 'yes'` to build/load the image with BuildKit caching. Set `ANDROID_SOURCE_DIR` and `ANDROID_BUILD_DIR` to override paths. Each target kit is accessible at `/opt/qt-target/ABI`; `QT_HOST_PATH`, `ANDROID_SDK_ROOT` and `ANDROID_NDK_ROOT` are set in the image. Projects can use the driver or invoke the kit's `bin/qt-cmake` directly. Persist Gradle and ccache directories outside the container if needed. The smoke workflow binds a persistent `GRADLE_USER_HOME` and caches Gradle's dependency and wrapper directories; transient repository errors are retried with bounded backoff. To reduce direct requests from hosted CI, the smoke build uses the [Google Cloud-hosted mirror of Maven Central](https://docs.cloud.google.com/docs/buildpacks/java#google-cloud-hosted-maven-central-mirror) through a CI-only Gradle init script; the Docker image does not impose repository settings on consuming projects. The smoke workflow cross-links Qt consumers for all default ABIs and builds a single-ABI APK; it does not execute an emulator.

For workflows that already use separate shell steps, set `shell-abi: arm64-v8a` (or another ABI installed in the image) on `setup-android`, then use `shell: ci-android {0}` for configure, build, install and target-tool steps. The runner workspace and temporary directory are mounted at their original absolute paths, so CMake build trees can be reused between steps. The shell exposes the selected kit as `QT_ROOT_DIR`, the image's `ANDROID_NDK_ROOT`, and mounts the runner's `~/.gradle` as `GRADLE_USER_HOME`. Keep dependency downloads and emulator execution on the host. Only the workspace/temp paths, Actions output/environment files and `ANDROID_API`/`ANDROID_MIN_API` are forwarded by default. Select extra environment variables with the space-separated `CI_ANDROID_ENV` variable; credentials are not forwarded implicitly. The NDK input accepts numeric SDK revisions and the equivalent `r27c` alias. Set `cmake-version` to an exact version when a project requires a CMake wheel rather than the distribution's CMake; the image includes it ahead of the system CMake, and caches the corresponding SDK configuration separately.

No registry publishing is enabled. Review all third-party redistribution terms before pushing images containing Qt or Android SDKs to a registry. For other CI environments, use the same Dockerfile or an appropriately authorized registry.

## macOS cross-compilation

The `osxcross-qt6` image can also be built outside GitHub Actions: `docker build -t osxcross-qt6:6.12.1 --build-arg QT_VERSION=6.12.1 docker/osxcross`. Run from an x86_64 Linux runner. The image contains distinct Linux-host and macOS-target Qt installations, an osxcross SDK/toolchain, ccache, Mach-O inspection, ad-hoc signing and DMG packaging tools. Both arm64 and x86_64 targets use the same image.

```yaml
steps:
  - uses: actions/checkout@v7
  - uses: Ri0n/ci-toolkit/actions/setup-osxcross@main
    id: sdk
    with:
      qt-version: '6.12.1'
  - run: |
      docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
        -v "$PWD:/src" -w /src ${{ steps.sdk.outputs.image }} \
        bash -euc '
          bash /opt/ci-toolkit/osxcross/configure.sh arm64 14.4 -DBUILD_TESTING=OFF
          cmake --build build-osxcross-arm64 --parallel 4
        '
```

The action uses BuildKit's GitHub Actions cache to avoid rebuilding unchanged layers in the caller's repository when no registry image is supplied. Use `qt-modules: ''` for Qt Base only. The caller chooses exact Qt version, architecture and minimum macOS version.

For an authorized shared registry image, set `image-ref` to the full registry reference containing `@sha256:<digest>`, and pin the action to the same reviewed recipe revision. The action pulls that exact Linux/amd64 image directly (no Buildx, local build, or GHA layer export), verifies its platform, exact Qt version, normalized module set and recipe fingerprint, and retags it locally. Missing or mismatched pinned images fail closed; do not silently rebuild a frozen release environment. With no `image-ref`, the existing local build path remains available. `cache-key` identifies the SDK configuration (including a published image's digest) for persistent compiler caches. Segment ccache by target architecture and this output, not by the entire dependency lock or workflow; ccache checks the actual compilation inputs.

The **Publish authorized macOS cross-compilation image** workflow is manually dispatched from `main` only, with explicit confirmation that redistribution is permitted. It builds the selected configuration, runs the same two-architecture smoke tests, publishes to GHCR, and records the immutable image digest and toolkit commit in the job summary. Review third-party SDK and Qt redistribution terms before enabling publication. Configure the package visibility and reader access for consuming repositories; when using a private registry, authenticate on the runner before calling the action. Do not pass registry credentials into the build container. Keep the published digest and action commit available for maintenance branches; never use a floating registry tag for release builds.

Pass additional CMake arguments after the deployment target. Set `OSXCROSS_EXTRA_ROOTS` to semicolon-separated absolute target dependency prefixes (e.g. the unpacked QCA SDK). Host binaries remain outside the target roots. Set `OSXCROSS_SOURCE_DIR`, `OSXCROSS_BUILD_DIR`, and, if needed, `OSXCROSS_SYSROOT` to override the defaults. Keep dependency selection, packaging and app bundle layout in the consuming project. Persist a caller-owned ccache directory between runs if desired. The driver generates a self-contained toolchain file in the build directory; nested CMake ExternalProject builds inherit the same target by passing that file, without forwarding separate architecture-specific cache entries.

`macos_macho.py ARCH DEPLOYMENT_TARGET FILE...` checks the selected architecture and recorded deployment targets. The workflow builds Qt Core shared-library and executable consumers with moc for both architectures; it does not execute macOS binaries. Keep native runtime smoke tests separately.

For Autotools and other non-CMake dependencies, use a subshell inside the same image.
The environment resolves the same SDK and tool prefix as the CMake driver.
Keep Linux build helpers on `CC_FOR_BUILD`.

```bash
(
  source /opt/ci-toolkit/osxcross/environment.sh
  osxcross_environment arm64 14.4
  ./configure --build="$(cc -dumpmachine)" --host="$OSXCROSS_HOST"
  make
)
```

### Optional macOS GStreamer SDK

Use the same official universal runtime and development installers for both macOS architectures. The Linux action verifies the caller's exact SHA256 digests on every run, caches only the installers, and extracts the framework without executing any Apple installer scripts. The `core` profile supplies headers and shared libraries for plugin compilation; `full` additionally extracts the upstream runtime plugins and their dependencies, plus development metadata. Static archives are omitted. Application packagers remain responsible for selecting redistributable plugins, relocating library paths, bundling licenses and signing.

```yaml
- uses: Ri0n/ci-toolkit/actions/prepare-macos-gstreamer@main # pin in production
  id: gst
  with:
    version: ${{ steps.deps.outputs.gstreamer_version }}
    runtime-sha256: ${{ steps.deps.outputs.gstreamer_runtime_sha256 }}
    devel-sha256: ${{ steps.deps.outputs.gstreamer_devel_sha256 }}
    profile: full
```

Mount `steps.gst.outputs.framework` read-only at `/Library/Frameworks/GStreamer.framework` inside the osxcross container. Set `PKG_CONFIG_LIBDIR=/Library/Frameworks/GStreamer.framework/Versions/1.0/lib/pkgconfig` and unset `PKG_CONFIG_PATH` and `PKG_CONFIG_SYSROOT_DIR` so Linux's pkg-config resolves target libraries only. Include the target prefix in `OSXCROSS_EXTRA_ROOTS`. The action also returns `prefix` and `pkg-config-dir` as absolute host paths. The Docker image contains Linux pkg-config.

Outside GitHub Actions, use `bash actions/prepare-macos-gstreamer/prepare.sh VERSION RUNTIME_SHA256 DEVEL_SHA256 FRAMEWORK_DIR DOWNLOAD_DIR core|full` with Python 3, curl, sha256sum and bsdtar installed. The framework destination must not already exist.

## NSIS on Windows

Use `Ri0n/ci-toolkit/actions/setup-nsis` in packaging jobs on Windows.
The default provider installs NSIS through Chocolatey and adds its directory
to PATH for subsequent steps. The `makensis` output gives the compiler path.

For MSYS2, run `msys2/setup-msys2` first and set `provider: msys2`.
This installs the UCRT64 host tool without changing the target environment.
Pass `${{ steps.nsis.outputs.makensis }}` to the MSYS2 shell through an
environment variable (assuming the setup step has `id: nsis`) and invoke
it as `"$COMPILER" installer.nsi` with that variable named `COMPILER`.
Both providers check the compiler with `-VERSION`.

## Native Qt 5 SDK for Windows (experimental)

The Windows Qt 5 SDK is built and tested separately under `sdk/windows-qt5`.
For consumers with a published SDK ZIP and its exact SHA-256, use
`actions/setup-windows-qt5` with `archive-url` and `sha256` inputs. It selects
the MSVC v142 x64 compiler, verifies the ZIP even on cache hits, extracts both
prefixes, and checks Qt's relocated prefix and native architecture. It exports
`QT_ROOT_DIR`, `OPENSSL_ROOT_DIR`, `ZLIB_ROOT` and both runtime bin directories.
The `qt-root` and `deps-root` outputs can be passed explicitly to CMake.
The caller owns the archive URL and checksum. The SDK is not MinGW ABI
compatible and Windows 7 runtime compatibility must be verified separately.

## Windows cross-compilation (experimental)

The `windows-cross-qt6` image targets x86_64 Windows with MinGW-w64 (GCC, POSIX threads). It builds the matching Windows Qt from verified official source, using the Linux Qt tools of the same version. It includes CMake, Ninja, ccache, NSIS, the cross compiler/linker/resource tools, Qt Core/GUI/Widgets, Quick, Svg, WebSockets, Multimedia, Qt Tools, Core5Compat and image formats. The first image build is expensive; subsequent builds can reuse the resulting SDK. This is not an MSVC-compatible SDK. ActiveQt is excluded: its Windows-only host tool `idc` cannot be supplied by the Linux Qt host SDK. The base image does not include FFmpeg; an optional Multimedia overlay is described below.

```sh
docker build -t windows-cross-qt6:6.12.1 docker/windows
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
  -v "$PWD:/src" -w /src windows-cross-qt6:6.12.1 \
  bash -euc '
    bash /opt/ci-toolkit/windows/configure.sh
    cmake --build build-windows-x86_64 --parallel 4
  '
```

Use `actions/setup-windows-cross` for GitHub Actions, or the Dockerfile in any other Linux x86_64 CI. When overriding `QT_VERSION`, also override `QT_SOURCE_SHA256` (the [official release mirrorlist](https://download.qt.io/official_releases/qt/6.12/6.12.1/single/qt-everywhere-src-6.12.1.tar.xz.mirrorlist) gives the checksum). `QT_SUBMODULES`, `QT_HOST_MODULES` and `QT_BUILD_JOBS` are independently configurable. The host module set must cover the tools needed by the complete target dependency graph (including optional dependencies, such as Qt Quick 3D tools for Qt Multimedia).

Pass project-specific flags to the driver; use `WINDOWS_EXTRA_ROOTS` for semicolon-separated absolute target dependency prefixes, `WINDOWS_SOURCE_DIR` for source and `WINDOWS_BUILD_DIR` for build directory overrides. The driver emits a reusable CMake toolchain for nested CMake projects. Build target dependencies with the same MinGW toolchain; do not mix in existing MSVC SDKs. Keep native Windows builds and runtime tests until the cross-built applications have been validated.

Use `image-ref` with a full immutable `ghcr.io/...@sha256:...` reference to reuse an authorized, tested SDK rather than rebuilding Qt. Pin `setup-windows-cross` to the reviewed toolkit commit used by the publisher. The action pulls exactly the Linux/amd64 image, validates Qt version, source archive checksum, target and host module sets, and Docker recipe fingerprint, and retags it locally. It fails closed on missing or incompatible images. Without `image-ref`, the existing local build and GitHub Actions layer-cache path remains available. Use `cache-key` to segment persistent compiler caches by SDK configuration.

The **Publish authorized Windows cross-compilation SDK** workflow publishes the default Qt/MinGW configuration to `ghcr.io/ri0n/ci-toolkit-windows-cross-qt6` only after an offline PE link test. Dispatch it from `main` as the repository owner with explicit authorization, or create an owner-authorized branch named `release/windows-cross-qt6-6.12.1-r1` pointing at the exact current main commit. The workflow leaves package visibility unchanged, publishes a unique traceable tag, re-pulls the digest and verifies it, and records the immutable reference in the job summary and a small artifact. Configure GHCR read access for consumer repositories separately; authenticate on the runner before pulling a private package. Do not pass registry credentials into build containers.

The SDK includes open-source Qt components and utilities (including GPL-licensed host modules), plus the Linux distribution toolchain. The Qt source version and checksum are recorded in image labels; the recipe specifies the official source archive and the tool installation procedure. Review redistribution terms, notices and corresponding-source availability before making the image available to external recipients. Publication to the owner's GHCR package does not by itself authorize public redistribution.

## Provenance

The osxcross recipe, toolchain, and Mach-O audit are adapted from [MatterLeast PR #654](https://github.com/Ri0n/matterleast/pull/654) and its current master version.

The version actions and tests are adapted from [MatterLeast PR #671](https://github.com/Ri0n/matterleast/pull/671). The original GPL-3.0 license text is retained in [COPYING](COPYING).

The Linux GStreamer SDK extractor is adapted from [PsiMedia PR #36](https://github.com/psi-im/psimedia/pull/36).

### FFmpeg-enabled Windows SDK overlay (experimental)

`docker/windows-multimedia` extends the immutable published Qt 6.12.1 MinGW SDK, rather than recompiling Qt from scratch. It builds shared FFmpeg 9.0.3 libraries from the checksum- and release-signature-verified source, then builds only the separately downloaded, checksum-verified Qt Multimedia 6.12.1 module with the matching Linux host tools. FFmpeg is selected as the default backend. The overlay verifies that the original Core, Gui, Widgets, WebSockets and Qml DLLs are unchanged and that the FFmpeg multimedia plugin imports the correct Windows DLLs.

```sh
base='ghcr.io/ri0n/ci-toolkit-windows-cross-qt6@sha256:64f6089f4c9d3dcc46c007e83d91333c0cabbcf27354a15f0bbb0a36b26d205d'
docker build --build-arg BASE_IMAGE="$base" -t windows-cross-multimedia:6.12.1 docker/windows-multimedia
bash tests/windows/smoke-image.sh windows-cross-multimedia:6.12.1
```

The overlay deliberately avoids GPL, nonfree and host-detected external codec libraries. It enables Windows-native hardware acceleration and TLS support; additional optional codecs may require explicitly pinned dependency SDKs. FFmpeg runtime DLLs are copied to the target Qt `bin` directory for consumers' normal deployment. Source identity, build configuration and license files are recorded in the SDK. The `windows-multimedia.yml` workflow builds the overlay, links an offline Win64 consumer, then runs a synthetic audio decoding probe using only the FFmpeg multimedia plugin on a Windows runner. The FFmpeg stage is cached before the module build, independently of whether the latter succeeds. Qt 6.12.1's FFmpeg plugin incorrectly spells the DWM import library `Dwmapi` for a case-sensitive Linux MinGW toolchain; the overlay adjusts that spelling to `dwmapi` only in the module sources. It does not alter or republish the base image. The **Publish authorized Windows FFmpeg SDK** workflow can be manually dispatched from `main` by the owner with explicit authorization, or triggered by creating an owner-authorized branch named `release/windows-multimedia-qt6-6.12.1-ffmpeg9.0.3-r1` pointing at the exact current `main` revision. It waits for the successful main compile and real Windows decoding test, reuses the main build cache, links an offline consumer, compares the runtime DLL hashes against the artifact that passed the Windows decoding test, and pushes a separately tagged image to `ghcr.io/ri0n/ci-toolkit-windows-cross-multimedia-qt6`. The job reports the immutable digest after pulling it back and checking its image identity. Package visibility is managed separately; review redistribution requirements before granting access.

## Windows 7/8 MinGW Qt5 toolchains

Use `actions/setup-legacy-qt5` on a clean `windows-2022` runner with
`arch: x86` (MINGW32, Qt 5.15.16) or `arch: x64` (MINGW64, Qt 5.15.19).
Pin the action to a reviewed commit. Subsequent steps use `shell: msys2 {0}`.
The `makensis` output points to the separate UCRT64 host tool.

For releases, set `image` to the exact published
`ghcr.io/ri0n/legacy-qt5-<arch>@sha256:<digest>` from the image manifest.
Authenticate Docker first if the package is private. The action caches the
installed tree by architecture and digest. On a miss it copies the toolchain
from the image without network access inside the container. A failed pull
stops the build. With no image specified a cold cache builds the checked-in
recipe locally. This bootstrap mode still needs the upstream packages.
The `local` input is reserved for testing the freshly built image in this repository.

The recipe adapts the signed archive installer from psi-im/psi at
ff1278bf6412257caa44e1bbc657163c3a38a39e. Update the i686 SHA-256 list and
archived packages in `docker/legacy-qt5`. Both images compile and run an
offline Qt/OpenSSL test before publication from main. Project SDKs (QCA,
QtKeychain, Iris, etc.) stay separately versioned. Testing on Server Core
does not establish Windows 7 runtime compatibility.
