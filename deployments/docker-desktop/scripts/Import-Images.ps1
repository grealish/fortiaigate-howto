#Requires -Version 7
<#
.SYNOPSIS
  Loads the FortiAIGate CPU-only images into Docker and tags them as Fortinet's CLI expects.
.EXAMPLE
  .\Import-Images.ps1 -ReleasePath C:\Downloads\fortiaigate
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ReleasePath,
    [string]$Version = '8.0.2',
    [string]$Build = '0055'
)
$ErrorActionPreference = 'Stop'
$components = 'api', 'webui', 'llm-gateway', 'logd', 'license_manager', 'guardrail', 'guardrail-scanner'
$tag = "$Version-build$Build"

# Resolve every archive first, so a missing file fails before anything is loaded.
# Browsers add " (1)" to repeated downloads and can leave 0-byte files behind.
$archives = [ordered]@{}
$missing = @()
foreach ($c in $components) {
    $pattern = '^FAIG_' + [regex]::Escape("$c-V$Version-build$Build") + '-FORTINET( \(\d+\))?\.tar$'
    $file = Get-ChildItem -LiteralPath $ReleasePath -File |
        Where-Object { $_.Name -match $pattern -and $_.Length -gt 0 } |
        Sort-Object Length -Descending | Select-Object -First 1
    if ($file) { $archives[$c] = $file.FullName } else { $missing += $c }
}
if ($missing) { throw "No usable $tag archive in '$ReleasePath' for: $($missing -join ', ')" }

foreach ($c in $archives.Keys) {
    $output = docker load -i $archives[$c]
    if ($LASTEXITCODE -ne 0) { throw "docker load failed for $c" }
    $source = $output | ForEach-Object { if ($_ -match '^Loaded image: (.+)$') { $Matches[1] } } | Select-Object -First 1
    if (-not $source) { throw "Could not read the image name from docker load output for ${c}: $output" }
    docker tag $source "fortiaigate/${c}:$tag"
    if ($LASTEXITCODE -ne 0) { throw "docker tag failed for $c" }
    Write-Host "OK  fortiaigate/${c}:$tag"
}
