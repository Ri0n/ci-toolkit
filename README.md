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

## macOS cross-compilation

Run from an x86_64 Linux GitHub runner. The image contains distinct Linux-host and macOS-target Qt installations, an osxcross SDK/toolchain, ccache, Mach-O inspection, ad-hoc signing and DMG packaging tools. Both arm64 and x86_64 targets use the same image.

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

The action uses BuildKit's GitHub Actions cache to avoid rebuilding unchanged layers in the caller's repository. Images are loaded locally; publishing shared prebuilt images is separate and is not enabled by default. Review third-party SDK and Qt redistribution terms before publishing any image. Use `qt-modules: ''` for Qt Base only. The caller chooses exact Qt version, architecture and minimum macOS version.

Pass additional CMake arguments after the deployment target. Set `OSXCROSS_EXTRA_ROOTS` to semicolon-separated absolute target dependency prefixes (e.g. the unpacked QCA SDK). Host binaries remain outside the target roots. Set `OSXCROSS_SOURCE_DIR`, `OSXCROSS_BUILD_DIR`, and, if needed, `OSXCROSS_SYSROOT` to override the defaults. Keep dependency selection, packaging and app bundle layout in the consuming project. Persist a caller-owned ccache directory between runs if desired. The driver generates a self-contained toolchain file in the build directory; nested CMake ExternalProject builds inherit the same target by passing that file, without forwarding separate architecture-specific cache entries.

`macos_macho.py ARCH DEPLOYMENT_TARGET FILE...` checks the selected architecture and recorded deployment targets. The workflow builds Qt Core shared-library and executable consumers with moc for both architectures; it does not execute macOS binaries. Keep native runtime smoke tests separately.

## Windows cross-compilation (experimental)

The `windows-cross-qt6` image targets x86_64 Windows with MinGW-w64 (GCC, POSIX threads). It builds the matching Windows Qt from verified official source, using the Linux Qt tools of the same version. It includes CMake, Ninja, ccache, NSIS, the cross compiler/linker/resource tools, Qt Core/GUI/Widgets, Quick, Svg, WebSockets, Multimedia, Qt Tools, Core5Compat and image formats. The first image build is expensive; subsequent builds can reuse the resulting SDK. This is not an MSVC-compatible SDK. ActiveQt is excluded: its Windows-only host tool `idc` cannot be supplied by the Linux Qt host SDK. No Wine runtime test or FFmpeg multimedia backend is included in this initial version.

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

Pass project-specific flags to the driver; use `WINDOWS_EXTRA_ROOTS` for semicolon-separated absolute target dependency prefixes, `WINDOWS_SOURCE_DIR` for source and `WINDOWS_BUILD_DIR` for build directory overrides. The driver emits a reusable CMake toolchain for nested CMake projects. Build target dependencies with the same MinGW toolchain; do not mix in existing MSVC SDKs. Keep native Windows builds and runtime tests until the cross-built applications have been validated. Image publication is not enabled by default.

## Provenance

The osxcross recipe, toolchain, and Mach-O audit are adapted from [MatterLeast PR #654](https://github.com/Ri0n/matterleast/pull/654) and its current master version.

The version actions and tests are adapted from [MatterLeast PR #671](https://github.com/Ri0n/matterleast/pull/671). The original GPL-3.0 license text is retained in [COPYING](COPYING).
