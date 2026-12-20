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
# Archive extraction must not consume the entire five-hour job timeout.
# Pass arguments directly to ProcessStartInfo, including paths with spaces.
function Invoke-TimedNative {
    param([string] $Program, [string[]] $Arguments, [int] $TimeoutSeconds = 300)
    $application = Get-Command -Name $Program -CommandType Application -ErrorAction Stop | Select-Object -First 1
    $start = [System.Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $application.Source
    $start.UseShellExecute = $false
    $start.WorkingDirectory = (Get-Location).ProviderPath
    foreach ($argument in $Arguments) { $start.ArgumentList.Add($argument) }
    $process = [System.Diagnostics.Process]::Start($start)
    try {
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            $process.Kill($true)
            $process.WaitForExit()
            throw "$Program exceeded ${TimeoutSeconds}s: $($Arguments -join ' ')"
        }
        if ($process.ExitCode -ne 0) {
            throw "$Program failed (exit $($process.ExitCode)): $($Arguments -join ' ')"
        }
    } finally {
        $process.Dispose()
    }
}
function Expand-QtSourceArchive {
    param([string] $Archive, [string] $Destination)
    $unpackDir = "$Destination.unpack"
    $tree = "$unpackDir/tree"
    New-Item -ItemType Directory -Path $unpackDir,$tree | Out-Null
    $tar = Join-Path $unpackDir ([IO.Path]::GetFileNameWithoutExtension($Archive))
    Write-Host "Decompressing XZ: $Archive"
    Invoke-TimedNative 7z.exe @('x',$Archive,"-o$unpackDir",'-y','-bsp1')
    if (-not (Test-Path -LiteralPath $tar -PathType Leaf)) { throw "Expected decompressed tar: $tar" }
    Write-Host "Extracting TAR: $tar"
    Invoke-TimedNative 7z.exe @('x',$tar,"-o$tree",'-y','-bsp1')
    $roots = @(Get-ChildItem -LiteralPath $tree -Force)
    if ($roots.Count -ne 1 -or -not $roots[0].PSIsContainer) {
        throw "Expected exactly one source directory in $Archive"
    }
    Move-Item -LiteralPath $roots[0].FullName -Destination $Destination
    Remove-Item -LiteralPath $unpackDir -Recurse -Force
    Write-Host "Extracted $Archive to $Destination"
}
function Get-VerifiedDownload {
    param([string] $Url, [string] $Hash, [string] $Destination)
    Write-Host "Downloading $Url"
    Invoke-TimedNative curl.exe @('--fail','--location','--retry','4','--retry-delay','3','--connect-timeout','30','--max-time','180','--retry-max-time','300','--output',$Destination,$Url) 330
    Write-Host "Verifying SHA256: $Destination"
    if ((Get-FileHash -Algorithm SHA256 $Destination).Hash.ToLowerInvariant() -ne $Hash) {
        throw "SHA256 mismatch: $Url"
    }
    Write-Host "SHA256 verified: $Destination"
}
function Get-PinnedGit {
    param([string] $Url, [string] $Commit, [string] $Destination)
    Write-Host "Fetching pinned source: $Url at $Commit"
    Invoke-Checked git @('init','--quiet',$Destination)
    Invoke-Checked git @('-C',$Destination,'remote','add','origin',$Url)
    Invoke-TimedNative git.exe @('-C',$Destination,'-c','core.longpaths=true','fetch','--depth=1','origin',$Commit) 600
    Invoke-TimedNative git.exe @('-C',$Destination,'-c','core.longpaths=true','checkout','--detach','FETCH_HEAD') 600
    $actual = (& git -C $Destination rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0 -or $actual -ne $Commit) { throw "Unexpected Git revision: $Url $actual" }
    Write-Host "Verified Git revision: $actual"
}

foreach ($module in $lock.modules) {
    Write-Host "Preparing Qt module: $($module.name)"
    $destination = "$src/$($module.name)"
    if ($module.PSObject.Properties.Name -contains 'git') {
        Get-PinnedGit $module.git $module.commit $destination
    } else {
        $archive = "$downloads/$($module.name).tar.xz"
        Get-VerifiedDownload $module.url $module.sha256 $archive
        Expand-QtSourceArchive $archive $destination
    }
    $licenseDir = "$stage/licenses/$($module.name)"
    New-Item -ItemType Directory -Force -Path $licenseDir | Out-Null
    $licenses = @(Get-ChildItem -LiteralPath $destination -File -Filter 'LICENSE*')
    if (-not $licenses) { throw "No licenses in $destination" }
    $licenses | Copy-Item -Destination $licenseDir
    Write-Host "Source ready: $($module.name)"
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
# zlib 1.4 uses libz on MSVC; check the native SDK before the long Qt build.
foreach ($file in @('lib/libz.lib','bin/libz.dll','include/zlib.h')) {
    if (-not (Test-Path -LiteralPath "$deps/$file" -PathType Leaf)) { throw "Missing pinned zlib SDK file: $file" }
}
$portList = (& "$vcpkg/vcpkg.exe" list | Out-String)
if ($LASTEXITCODE -ne 0) { throw 'vcpkg list failed' }
Set-Content "$stage/vcpkg-packages.txt" $portList

Get-VerifiedDownload $lock.jom.url $lock.jom.sha256 "$downloads/jom.zip"
Expand-Archive "$downloads/jom.zip" "$Work/jom"
$jom = "$Work/jom/jom.exe"
if (-not (Test-Path $jom)) { throw 'jom not found' }

# The vcpkg triplet still targets Windows 7. Qt's MSVC sources use a modern
# Windows SDK for declarations such as FILE_ID_INFO, even when Qt selects
# the Windows 7 implementation at runtime. Do not force WINVER/_WIN32_WINNT
# to 0x0601 globally; use the stock Qt MSVC mkspec and runtime fallbacks.
if ("$env:CL $env:_CL_" -match '(?i)(?:_WIN32_WINNT|WINVER)\s*=') {
    throw 'Remove externally supplied Windows API version overrides from CL/_CL_'
}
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
    Write-Host "Configuring QtBase"
    Invoke-Checked "$src/qtbase/configure.bat" $configure
    Write-Host "Compiling QtBase"
    Invoke-Checked $jom @('-j',"$jobs")
    Invoke-Checked $jom @('-j',"$jobs",'install')
} finally { Pop-Location }
$qmake = "$qt/bin/qmake.exe"
foreach ($module in $lock.modules | Select-Object -Skip 1) {
    $name = $module.name
    New-Item -ItemType Directory "$build/$name" | Out-Null
    Push-Location "$build/$name"
    try {
        Write-Host "Configuring $name"
        Invoke-Checked $qmake @("$src/$name","CONFIG+=release")
        Write-Host "Compiling $name"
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
Set-Content "$stage/toolchain.txt" "VCToolsVersion=$env:VCToolsVersion; WindowsSDKVersion=$env:WindowsSDKVersion; architecture=x64; native dependency target=$($lock.target_windows); Qt target=stock MSVC mkspec"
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
