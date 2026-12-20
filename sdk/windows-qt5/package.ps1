# Package a completed SDK stage and verify the exact archive before generating its checksum.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $Stage,
    [Parameter(Mandatory)][string] $Work,
    [Parameter(Mandatory)][string] $Output
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$lock = Get-Content "$PSScriptRoot/sources.lock.json" -Raw | ConvertFrom-Json
if ($env:VCToolsVersion -notlike "$($lock.toolset).*" -or $env:VSCMD_ARG_TGT_ARCH -ne 'x64') {
    throw "Expected x64 MSVC $($lock.toolset), got $env:VCToolsVersion / $env:VSCMD_ARG_TGT_ARCH"
}
$Stage = [IO.Path]::GetFullPath($Stage)
$Work = [IO.Path]::GetFullPath($Work)
$Output = [IO.Path]::GetFullPath($Output)
if (Test-Path $Work) { throw "Work directory must not exist: $Work" }
foreach ($file in @('sources.lock.json','x64-win7.cmake','build.ps1')) {
    if ((Get-FileHash -Algorithm SHA256 "$Stage/$file").Hash -ne (Get-FileHash -Algorithm SHA256 "$PSScriptRoot/$file").Hash) {
        throw "SDK stage does not match the current build input: $file"
    }
}
New-Item -ItemType Directory -Force -Path $Work,$Output | Out-Null
$pack = "$Work/pack"
Copy-Item -LiteralPath $Stage -Destination $pack -Recurse
Copy-Item "$PSScriptRoot/package.ps1" "$pack/package.ps1"
Copy-Item "$PSScriptRoot/smoke.ps1" "$pack/smoke.ps1"
Copy-Item "$PSScriptRoot/smoke" "$pack/smoke" -Recurse

function Invoke-Checked {
    param([string] $Program, [string[]] $Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed (exit $LASTEXITCODE)" }
}
$basename = "qt-$($lock.qt)-kde-msvc142-x64-win7-sdk"
$zip = "$Output/$basename.zip"
if ((Test-Path $zip) -or (Test-Path "$zip.sha256")) { throw "Refusing to overwrite $zip or its checksum" }
Push-Location $pack
try { Invoke-Checked 7z.exe @('a','-tzip','-mx=5',$zip,'.\*') }
finally { Pop-Location }
# Smoke-test the actual final ZIP at a new location, on a clean CI runner.
Remove-Item -LiteralPath $pack -Recurse -Force
$extracted = "$Work/extracted"
Invoke-Checked 7z.exe @('x',$zip,"-o$extracted",'-y')
& "$PSScriptRoot/smoke.ps1" -Sdk $extracted -Build "$Work/smoke"
$hash = (Get-FileHash -Algorithm SHA256 $zip).Hash.ToLowerInvariant()
Set-Content "$zip.sha256" "$hash  $basename.zip" -Encoding ascii
