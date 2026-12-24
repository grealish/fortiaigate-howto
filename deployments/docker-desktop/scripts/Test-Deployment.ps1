#Requires -Version 7
<#
.SYNOPSIS
  Checks a CPU-only deployment: containers, routes from Windows, and readiness inside the stack.
.DESCRIPTION
  Exits 1 if any check fails. This does not send a prompt to a model.
#>
[CmdletBinding()]
param([int]$HttpsPort = 443)
$image = if ($env:FAIG_HELPER_IMAGE) { $env:FAIG_HELPER_IMAGE } else { 'faig-deploy-helper:local' }
$script:failed = 0
function Write-Check([string]$Name, [bool]$Ok, [string]$Detail) {
    if (-not $Ok) { $script:failed++ }
    '{0}  {1,-34} {2}' -f $(if ($Ok) { 'PASS' } else { 'FAIL' }), $Name, $Detail
}

foreach ($c in 'nginx', 'webui', 'api', 'llm-gateway', 'guardrail', 'policy-guard', 'license-manager', 'logd', 'postgres', 'redis') {
    $state = docker inspect "faig-$c" --format '{{.State.Status}}{{if .State.Health}}/{{.State.Health.Status}}{{end}}' 2>$null
    Write-Check "container faig-$c" ($state -in 'running', 'running/healthy') "$state"
}

# curl.exe ships with Windows. -k: the generated certificate is self-signed.
$ui = curl.exe -ks -o NUL -w '%{http_code}' --max-time 10 "https://localhost:$HttpsPort/ui"
Write-Check 'https /ui' ($ui -eq '200') "HTTP $ui"
$ai = curl.exe -ks -o NUL -w '%{http_code}' --max-time 10 "https://localhost:$HttpsPort/ai/"
Write-Check 'https /ai/ reaches the gateway' ($ai -match '^[234]') "HTTP $ai (403 is expected before a licence is imported)"

# These ports are not published, so probe them from a container on the stack's network.
$probe = @'
for h in faig-guardrail faig-policy-guard; do timeout 5 bash -c "exec 3<>/dev/tcp/$h/50052" 2>/dev/null && echo "$h open" || echo "$h closed"; done
echo "faig-llm-gateway $(curl -s -o /dev/null -w '%{http_code}' --max-time 8 http://faig-llm-gateway:8080/fortiaigate/health/readiness)"
echo "faig-license-manager $(curl -ks -o /dev/null -w '%{http_code}' --max-time 8 https://faig-license-manager:9443/readyz)"
'@ -replace "`r", ''
$lines = @($probe | docker run --rm -i --network fortiaigate_default $image bash -s)
if ($lines.Count -ne 4) { Write-Check 'internal readiness probes' $false 'probe container did not run' }
foreach ($line in $lines) {
    $name, $result = $line -split ' ', 2
    Write-Check "ready $name" ($result -in 'open', '200') $result
}

if ($script:failed) { "`n$script:failed check(s) failed"; exit 1 }
"`nAll checks passed"
