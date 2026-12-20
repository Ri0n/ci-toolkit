[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $Url,
    [Parameter(Mandatory)][string] $Sha256
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($env:RUNNER_OS -ne 'Windows' -or $env:VCToolsVersion -notlike '14.29.*' -or $env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    throw 'Expected Windows x64 MSVC v142 (14.29)'
}
if ($Sha256 -notmatch '^[a-fA-F0-9]{64}$') { throw 'An exact SHA-256 digest is required' }
if (-not ([uri]$Url).IsAbsoluteUri -or ([uri]$Url).Scheme -ne 'https') { throw 'An HTTPS archive URL is required' }
$Sha256 = $Sha256.ToLowerInvariant()
$download = Join-Path $env:RUNNER_TEMP 'ci-toolkit-qt5-download'
$sdk = Join-Path $env:RUNNER_TEMP 'ci-toolkit-qt5'
$archive = Join-Path $download "$Sha256.zip"
if (Test-Path $sdk) { throw "SDK destination already exists: $sdk" }
New-Item -ItemType Directory -Force -Path $download | Out-Null
if (-not (Test-Path -LiteralPath $archive -PathType Leaf)) {
    & curl.exe --fail --location --proto '=https' --proto-redir '=https' --retry 3 --retry-delay 3 --connect-timeout 30 --max-time 300 --output "$archive.part" $Url
    if ($LASTEXITCODE -ne 0) { throw "SDK download failed: $LASTEXITCODE" }
    Move-Item -LiteralPath "$archive.part" -Destination $archive
}
if ((Get-FileHash -Algorithm SHA256 $archive).Hash.ToLowerInvariant() -ne $Sha256) {
    throw 'SDK archive SHA-256 mismatch'
}
& 7z.exe x $archive "-o$sdk" -y
if ($LASTEXITCODE -ne 0) { throw 'SDK archive extraction failed' }
$qt = "$sdk/qt"
$deps = "$sdk/deps"
$env:PATH = "$qt/bin;$deps/bin;$env:PATH"
$lock = Get-Content "$sdk/sources.lock.json" -Raw | ConvertFrom-Json
if ($lock.toolset -ne '14.29' -or $lock.architecture -ne 'x64') { throw 'SDK toolchain mismatch' }
$version = (& "$qt/bin/qmake.exe" -query QT_VERSION).Trim()
if ($LASTEXITCODE -ne 0 -or $version -ne $lock.qt) { throw "SDK Qt version mismatch: $version" }
$prefix = (& "$qt/bin/qmake.exe" -query QT_INSTALL_PREFIX).Trim().Replace('\','/')
if ($LASTEXITCODE -ne 0 -or $prefix -ne $qt.Replace('\','/')) { throw "Non-relocatable Qt SDK: $prefix" }
foreach ($file in @("$qt/bin/Qt5Core.dll","$qt/lib/cmake/Qt5/Qt5Config.cmake","$deps/lib/libcrypto.lib","$deps/lib/libssl.lib","$deps/lib/libz.lib")) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing SDK file: $file" }
}
$headers = (& dumpbin.exe /HEADERS "$qt/bin/Qt5Core.dll" | Out-String)
if ($LASTEXITCODE -ne 0 -or $headers -notmatch '8664 machine \(x64\)') { throw 'Qt5Core is not x64 PE' }
$imports = (& dumpbin.exe /DEPENDENTS "$qt/bin/Qt5Core.dll" | Out-String)
if ($LASTEXITCODE -ne 0 -or $imports -match '(?i)(libgcc|libstdc\+\+|vcruntime\d+d\.dll|msvcp\d+d\.dll)') { throw 'Unexpected Qt runtime dependencies' }
"qt-root=$qt" >> $env:GITHUB_OUTPUT
"deps-root=$deps" >> $env:GITHUB_OUTPUT
"QT_ROOT_DIR=$qt" >> $env:GITHUB_ENV
"OPENSSL_ROOT_DIR=$deps" >> $env:GITHUB_ENV
"ZLIB_ROOT=$deps" >> $env:GITHUB_ENV
"$deps/bin" >> $env:GITHUB_PATH
"$qt/bin" >> $env:GITHUB_PATH
Write-Host "Verified Qt $version native MSVC SDK ($Sha256)"
