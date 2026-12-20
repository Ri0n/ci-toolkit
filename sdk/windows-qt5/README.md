# Experimental native Qt 5 SDK (MSVC x64)

Build on Windows using the VS 2019 (v142, 14.29) x64 toolset, via
`windows-qt5-sdk.yml`. The vcpkg triplet targets Windows 7, following the existing
legacy PsiMedia build. Qt itself uses the stock MSVC mkspec and its runtime
Windows version checks rather than forcing Win7 preprocessor definitions on
modern Windows SDK headers. Running on the hosted Windows runner does **not**
establish Windows 7 compatibility. A real Windows 7 integration run is still
required before switching any product's release packaging.

The locked QtBase and QtSvg revisions are from the KDE Qt 5 Patch Collection,
matching the MSYS2 source provenance. The other modules use Qt 5.15.19 source
archives checked against pinned SHA-256 hashes. No QtWebKit, QtWebEngine,
QtQuick or MSYS2 binaries are included. The release-only shared SDK includes
QtBase, QtSvg, QtTools, QtMultimedia, QtWinExtras, QtImageFormats and
QtTranslations, as well as the pinned vcpkg OpenSSL, zlib, hunspell, minizip and
libsrtp dependency tree. The SDK is generic: QCA, Iris, JDNS, PsiMedia,
plugins and product-specific dependencies remain independently versioned.

The native workflow caches only the completed installed SDK, keyed by the build script,
source lock, vcpkg triplet, and selected MSVC/Windows SDK versions. The build job
passes an explicitly unverified, short-lived intermediate archive to the packaging
job on a separate Windows runner. Changes to packaging or smoke tests do not invalidate
the build cache; rerunning only a failed packaging job reuses the intermediate artifact.
The packaging job tests the final ZIP extracted into a different location with CMake, Qt's Windows
platform plugin, Qt SVG, SQLite and the linked OpenSSL 3 backend, and checks
the presence of the common native libraries. Only a successful packaging job uploads the verified SDK artifact
containing the ZIP and its SHA-256 file; the intermediate artifact is not suitable for
consumption. The build workflow does not create/update a release.

For an explicitly authorized, CI-only SDK prerelease, check in a manifest under
`releases/` with the successful workflow SHA, artifact ID, both SHA-256 digests,
and exact native source archives. Create `release/<manifest-tag>` on the reviewed
`main` commit to run the promotion workflow. It verifies the exact artifact,
collects the pinned Qt and native source archives and vcpkg recipes, creates a
fixed tag pointing to the build commit, and publishes the checked assets without
rebuilding Qt. It never replaces an existing published release or moves a tag.
The ZIP contains the Qt and native dependency prefixes (`qt/` and `deps/`),
source lock, Qt licenses, vcpkg package list and build configuration. The CI-only prerelease does not establish product compatibility; additional
product-level testing and corresponding-source distribution are required before
consuming it in a product release.

To reproduce in an x64 v142 developer shell, use a new, short work directory:

```powershell
./sdk/windows-qt5/build.ps1 -Work C:/qt5sdk -InstallStage C:/qt5sdk-stage
./sdk/windows-qt5/package.ps1 -Stage C:/qt5sdk-stage -Work C:/qt5sdk-package -Output C:/qt5sdk-artifacts
```

A consumer must use the same MSVC-compatible ABI; this SDK is **not**
binary-compatible with MinGW. Set `CMAKE_PREFIX_PATH` to the extracted
`qt` and `deps` directories and include both `bin` directories in PATH
for development/tests. Do not silently switch existing jobs to this SDK
until the real product integration and packaging tests pass.
