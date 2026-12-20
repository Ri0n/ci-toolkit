[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $Sdk,
    [Parameter(Mandatory)][string] $Build
)
$ErrorActionPreference = 'Stop'
$Sdk = [IO.Path]::GetFullPath($Sdk)
$qt = "$Sdk/qt"
$deps = "$Sdk/deps"
$env:PATH = "$qt/bin;$deps/bin;$env:PATH"
$env:QT_QPA_PLATFORM = 'windows'
$env:QT_PLUGIN_PATH = "$qt/plugins"
$env:QT_QPA_PLATFORM_PLUGIN_PATH = "$qt/plugins/platforms"
$reportedVersion = (& "$qt/bin/qmake.exe" -query QT_VERSION).Trim()
if ($LASTEXITCODE -ne 0 -or $reportedVersion -ne '5.15.19') { throw "Unexpected Qt version: $reportedVersion" }
$reportedPrefix = (& "$qt/bin/qmake.exe" -query QT_INSTALL_PREFIX).Trim().Replace('\','/')
if ($LASTEXITCODE -ne 0 -or $reportedPrefix -ne $qt.Replace('\','/')) { throw "Non-relocatable prefix: $reportedPrefix" }
& "$qt/bin/lrelease.exe" -version
if ($LASTEXITCODE -ne 0) { throw 'lrelease failed' }
foreach ($file in @('qmake.exe','moc.exe','uic.exe','rcc.exe','windeployqt.exe','Qt5Core.dll','Qt5Network.dll','Qt5Widgets.dll','Qt5Svg.dll','Qt5Multimedia.dll','Qt5WinExtras.dll')) {
    if (-not (Test-Path "$qt/bin/$file")) { throw "Missing $file" }
}
foreach ($pattern in @('libcrypto*.dll','libssl*.dll','libz.dll')) {
    if (-not (Get-ChildItem "$deps/bin" -File -Filter $pattern)) { throw "Missing $pattern" }
}
foreach ($pattern in @('*hunspell*.lib','*minizip*.lib','*srtp*.lib','libz.lib')) {
    if (-not (Get-ChildItem "$deps/lib" -File -Filter $pattern)) { throw "Missing $pattern" }
}
if (-not (Test-Path "$qt/plugins/platforms/qwindows.dll")) { throw 'Windows platform plugin missing' }
if (-not (Get-ChildItem "$qt/translations" -Filter 'qt_*.qm')) { throw 'Qt translations missing' }
& cmake -S "$PSScriptRoot/smoke" -B $Build -G Ninja "-DCMAKE_BUILD_TYPE=Release" "-DCMAKE_PREFIX_PATH=$qt;$deps" "-DQt5_DIR=$qt/lib/cmake/Qt5" "-DOPENSSL_ROOT_DIR=$deps" "-DZLIB_ROOT=$deps" "-DCMAKE_FIND_USE_PACKAGE_REGISTRY=OFF" "-DCMAKE_FIND_USE_SYSTEM_PACKAGE_REGISTRY=OFF"
if ($LASTEXITCODE -ne 0) { throw 'CMake configure failed' }
& cmake --build $Build
if ($LASTEXITCODE -ne 0) { throw 'CMake build failed' }
& "$Build/qt5_sdk_smoke.exe"
if ($LASTEXITCODE -ne 0) { throw 'SDK runtime smoke failed' }

# Verify compiler architecture and reject accidental debug/MinGW runtime linkage.
$headers = (& dumpbin.exe /HEADERS "$qt/bin/Qt5Core.dll" | Out-String)
if ($LASTEXITCODE -ne 0 -or $headers -notmatch '8664 machine \(x64\)') { throw 'Qt5Core is not x64 PE' }
$imports = (& dumpbin.exe /DEPENDENTS "$qt/bin/Qt5Core.dll" | Out-String)
if ($LASTEXITCODE -ne 0 -or $imports -match '(?i)(libgcc|libstdc\+\+|vcruntime\d+d\.dll|msvcp\d+d\.dll)') { throw 'Unexpected Qt runtime dependencies' }
