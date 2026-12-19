# Build a native, release-only Qt 5 SDK. Run in an x64 MSVC v142 environment.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $Work,
    [Parameter(Mandatory)][string] $Output
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$lock = Get-Content "$PSScriptRoot/sources.lock.json" -Raw | ConvertFrom-Json
if ($env:VCToolsVersion -notlike "$($lock.toolset).*" -or $env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    throw "Expected x64 MSVC $($lock.toolset), got $env:VCToolsVersion / $env:VSCMD_ARG_TGT_ARCH"
}
if (Test-Path $Work) { throw "Work directory must not exist: $Work" }
$Work = [IO.Path]::GetFullPath($Work)
$Output = [IO.Path]::GetFullPath($Output)
$src = "$Work/src"
$build = "$Work/build"
$stage = "$Work/stage"
$qt = "$stage/qt"
$deps = "$stage/deps"
$downloads = "$Work/downloads"
New-Item -ItemType Directory -Force -Path $src,$build,$qt,$downloads,$Output | Out-Null

function Invoke-Checked {
    param([string] $Program, [string[]] $Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed (exit $LASTEXITCODE)" }
}
function Get-VerifiedDownload {
    param([string] $Url, [string] $Hash, [string] $Destination)
    Invoke-Checked curl.exe @('--fail','--location','--retry','4','--retry-delay','3','--output',$Destination,$Url)
    if ((Get-FileHash -Algorithm SHA256 $Destination).Hash.ToLowerInvariant() -ne $Hash) {
        throw "SHA256 mismatch: $Url"
    }
}
function Get-PinnedGit {
    param([string] $Url, [string] $Commit, [string] $Destination)
    Invoke-Checked git @('init','--quiet',$Destination)
    Invoke-Checked git @('-C',$Destination,'remote','add','origin',$Url)
    Invoke-Checked git @('-C',$Destination,'-c','core.longpaths=true','fetch','--depth=1','origin',$Commit)
    Invoke-Checked git @('-C',$Destination,'-c','core.longpaths=true','checkout','--detach','FETCH_HEAD')
    $actual = (& git -C $Destination rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0 -or $actual -ne $Commit) { throw "Unexpected Git revision: $Url $actual" }
}

# Pin the native dependency graph independently of the runner's vcpkg checkout.
$vcpkg = "$Work/vcpkg"
Get-PinnedGit $lock.vcpkg.git $lock.vcpkg.commit $vcpkg
Invoke-Checked "$vcpkg/bootstrap-vcpkg.bat" @('-disableMetrics')
$env:VCPKG_DISABLE_METRICS = '1'
$env:VCPKG_ROOT = $vcpkg
$env:VCPKG_INSTALLATION_ROOT = $vcpkg
$ports = @($lock.vcpkg.ports | ForEach-Object { "$($_):x64-win7" })
Invoke-Checked "$vcpkg/vcpkg.exe" (@('install',"--overlay-triplets=$PSScriptRoot",'--host-triplet=x64-windows') + $ports)
$installed = "$vcpkg/installed/x64-win7"
Copy-Item -LiteralPath $installed -Destination $deps -Recurse
$portList = (& "$vcpkg/vcpkg.exe" list | Out-String)
if ($LASTEXITCODE -ne 0) { throw 'vcpkg list failed' }
Set-Content "$stage/vcpkg-packages.txt" $portList

Get-VerifiedDownload $lock.jom.url $lock.jom.sha256 "$downloads/jom.zip"
Expand-Archive "$downloads/jom.zip" "$Work/jom"
$jom = "$Work/jom/jom.exe"
if (-not (Test-Path $jom)) { throw 'jom not found' }

foreach ($module in $lock.modules) {
    $destination = "$src/$($module.name)"
    if ($module.PSObject.Properties.Name -contains 'git') {
        Get-PinnedGit $module.git $module.commit $destination
    } else {
        $archive = "$downloads/$($module.name).tar.xz"
        Get-VerifiedDownload $module.url $module.sha256 $archive
        New-Item -ItemType Directory -Path $destination | Out-Null
        Invoke-Checked tar.exe @('-xf',$archive,'-C',$destination,'--strip-components=1')
    }
    $licenseDir = "$stage/licenses/$($module.name)"
    New-Item -ItemType Directory -Force -Path $licenseDir | Out-Null
    $licenses = @(Get-ChildItem -LiteralPath $destination -File -Filter 'LICENSE*')
    if (-not $licenses) { throw "No licenses in $destination" }
    $licenses | Copy-Item -Destination $licenseDir
}

# Keep the Windows 7 target convention used by the existing legacy MSVC build.
$env:CL = "/D_WIN32_WINNT=$($lock.target_windows) /DWINVER=$($lock.target_windows)"
$env:PATH = "$qt/bin;$deps/bin;$Work/jom;$env:PATH"
$jobs = [Math]::Max(1, [Math]::Min(4, [Environment]::ProcessorCount))
$configure = @(
    '-prefix', $qt, '-platform', 'win32-msvc', '-release', '-shared',
    '-opensource', '-confirm-license', '-nomake', 'examples', '-nomake', 'tests',
    '-opengl', 'desktop', '-no-angle', '-no-icu', '-no-dbus',
    '-openssl-linked', "OPENSSL_PREFIX=$deps",
    '-qt-zlib', '-qt-libpng', '-qt-libjpeg', '-qt-pcre', '-qt-harfbuzz', '-qt-freetype'
)
Set-Content "$stage/qt-configure.txt" ($configure -join ' ')
New-Item -ItemType Directory "$build/qtbase" | Out-Null
Push-Location "$build/qtbase"
try {
    Invoke-Checked "$src/qtbase/configure.bat" $configure
    Invoke-Checked $jom @('-j',"$jobs")
    Invoke-Checked $jom @('-j',"$jobs",'install')
} finally { Pop-Location }
$qmake = "$qt/bin/qmake.exe"
foreach ($module in $lock.modules | Select-Object -Skip 1) {
    $name = $module.name
    New-Item -ItemType Directory "$build/$name" | Out-Null
    Push-Location "$build/$name"
    try {
        Invoke-Checked $qmake @("$src/$name","CONFIG+=release")
        Invoke-Checked $jom @('-j',"$jobs")
        Invoke-Checked $jom @('-j',"$jobs",'install')
    } finally { Pop-Location }
}

# Explicit relative Qt prefix, independent of the original build directory.
Set-Content "$qt/bin/qt.conf" @('[Paths]', 'Prefix=..') -Encoding ascii
Copy-Item "$PSScriptRoot/sources.lock.json" "$stage/sources.lock.json"
Copy-Item "$PSScriptRoot/x64-win7.cmake" "$stage/x64-win7.cmake"
Copy-Item "$PSScriptRoot/build.ps1" "$stage/build.ps1"
Copy-Item "$PSScriptRoot/smoke.ps1" "$stage/smoke.ps1"
Copy-Item "$PSScriptRoot/smoke" "$stage/smoke" -Recurse
Set-Content "$stage/toolchain.txt" "VCToolsVersion=$env:VCToolsVersion; WindowsSDKVersion=$env:WindowsSDKVersion; architecture=x64; target=$($lock.target_windows)"
# Rename the installed tree so stale absolute Qt/deps references fail the smoke test.
$relocated = "$Work/relocated"
Move-Item -LiteralPath $stage -Destination $relocated
$env:PATH = "$relocated/qt/bin;$relocated/deps/bin;$($env:PATH.Replace("$qt/bin;$deps/bin;",''))"
$basename = "qt-$($lock.qt)-kde-msvc142-x64-win7-sdk"
$zip = "$Output/$basename.zip"
if (Test-Path $zip) { throw "Refusing to overwrite $zip" }
Push-Location $relocated
try { Invoke-Checked 7z.exe @('a','-tzip','-mx=5',$zip,'.\*') }
finally { Pop-Location }
# Smoke-test the actual ZIP, not just the staging directory.
Remove-Item -LiteralPath $relocated -Recurse -Force
$extracted = "$Work/extracted"
Invoke-Checked 7z.exe @('x',$zip,"-o$extracted",'-y')
$env:PATH = $env:PATH.Replace("$relocated/qt/bin;$relocated/deps/bin;",'')
& "$PSScriptRoot/smoke.ps1" -Sdk $extracted -Build "$Work/smoke"
$hash = (Get-FileHash -Algorithm SHA256 $zip).Hash.ToLowerInvariant()
Set-Content "$zip.sha256" "$hash  $basename.zip" -Encoding ascii
