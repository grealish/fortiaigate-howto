#Requires -Version 7
<#
.SYNOPSIS
  Builds the helper image, creates the state volume and copies Fortinet's CLI into it.
.DESCRIPTION
  Safe to re-run. Existing deployment state in the volume is left alone; only the CLI script is replaced.
.EXAMPLE
  .\Initialize-Helper.ps1 -ReleasePath C:\Downloads\fortiaigate
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ReleasePath,
    [string]$Version = '8.0.2',
    [string]$Build = '0055'
)
$ErrorActionPreference = 'Stop'
$image = if ($env:FAIG_HELPER_IMAGE) { $env:FAIG_HELPER_IMAGE } else { 'faig-deploy-helper:local' }
$volume = if ($env:FAIG_VOLUME) { $env:FAIG_VOLUME } else { 'faig-deploy-data' }

$pattern = '^FAIG_deploy-docker-compose-cli-' + [regex]::Escape("V$Version-build$Build") + '-FORTINET( \(\d+\))?\.tar\.gz$'
$archive = Get-ChildItem -LiteralPath $ReleasePath -File |
    Where-Object { $_.Name -match $pattern -and $_.Length -gt 0 } | Select-Object -First 1
if (-not $archive) { throw "No deploy-docker-compose-cli archive for $Version-build$Build in '$ReleasePath'" }

docker build -q -t $image (Join-Path $PSScriptRoot '..\helper')
if ($LASTEXITCODE -ne 0) { throw 'Helper image build failed' }

docker volume create $volume | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Could not create volume $volume" }
docker run --rm --user 0 --entrypoint /bin/sh -v "${volume}:/state" -v "$($archive.DirectoryName):/release:ro" $image `
    -c 'set -e; tar -xzf "/release/$1" -C /tmp; f=$(find /tmp -name deploy-docker-compose.sh | head -n 1); test -n "$f"; install -o 1000 -g 1000 -m 0755 "$f" /state/deploy-docker-compose.sh; chown 1000:1000 /state; chmod 700 /state' `
    sh $archive.Name
if ($LASTEXITCODE -ne 0) { throw 'Could not copy the CLI into the volume' }
Write-Host "OK  $image and volume $volume are ready. Next: .\faig.ps1"
