$ErrorActionPreference = 'Stop'
# A freshly provisioned runner can start the job before Docker opens its pipe.
for ($attempt = 1; $attempt -le 12; $attempt++) {
  $os = docker info --format '{{.OSType}}'
  if ($LASTEXITCODE -eq 0 -or $attempt -eq 12) { break }
  Start-Sleep -Seconds 5
}
if ($LASTEXITCODE -ne 0 -or $os -ne 'windows') { throw 'Windows Docker engine required' }
$base = 'mcr.microsoft.com/windows/servercore:ltsc2022'
docker pull $base
if ($LASTEXITCODE -ne 0) { throw 'Cannot pull Server Core' }
$baseDigest = docker image inspect $base --format '{{index .RepoDigests 0}}'
if ($LASTEXITCODE -ne 0 -or $baseDigest -notmatch '@sha256:[a-f0-9]{64}$') { throw 'Missing base image digest' }

# Pin the upstream bootstrap release as well as verifying its hash.
$releaseTag = '2026-12-16'
$assetName = 'msys2-base-x86_64-20261216.sfx.exe'
$download = "https://github.com/msys2/msys2-installer/releases/download/$releaseTag/$assetName"
$release = gh api "repos/msys2/msys2-installer/releases/tags/$releaseTag" | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'Cannot resolve MSYS2 installer' }
$assets = @($release.assets | Where-Object { $_.name -eq $assetName })
$sha = ''
if ($assets.Count -eq 1 -and $assets[0].digest -match '^sha256:([a-f0-9]{64})$') {
  $sha = $Matches[1]
} else {
  # Older API responses omit asset digest; MSYS2 also publishes
  # checksums alongside the release binaries.
  $release.assets | Select-Object name,digest | Format-Table
  $checksum = (Invoke-WebRequest -UseBasicParsing -Uri "$download.sha256").Content
  if ($checksum -notmatch '(?i)^\s*([a-f0-9]{64})(?:\s|$)') { throw 'Invalid upstream checksum' }
  $sha = $Matches[1].ToLowerInvariant()
}

$context = Join-Path $PSScriptRoot '../../docker/legacy-qt5'
$image = $env:LOCAL_IMAGE
docker build --isolation=process --tag $image `
  --label "org.opencontainers.image.base.name=$baseDigest" `
  --label "org.opencontainers.image.source=https://github.com/Ri0n/ci-toolkit" `
  --label "org.opencontainers.image.revision=$env:GITHUB_SHA" `
  --build-arg "BASE_IMAGE=$baseDigest" `
  --build-arg "MSYS2_INSTALLER_URL=$download" `
  --build-arg "MSYS2_INSTALLER_SHA256=$sha" `
  --build-arg "TARGET_MSYSTEM=$env:TARGET_MSYSTEM" $context
if ($LASTEXITCODE -ne 0) { throw 'Toolchain image build failed' }
