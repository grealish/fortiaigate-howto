#Requires -Version 7
# Runs Fortinet's deployment CLI, or its compose.sh wrapper, against Docker Desktop.
#
#   .\faig.ps1                             interactive menu / first-run wizard
#   .\faig.ps1 --self-test                 any CLI option
#   .\faig.ps1 compose ps -a               any docker compose command
#   .\faig.ps1 compose logs --tail 100 api
$ErrorActionPreference = 'Stop'
$image = if ($env:FAIG_HELPER_IMAGE) { $env:FAIG_HELPER_IMAGE } else { 'faig-deploy-helper:local' }
$volume = if ($env:FAIG_VOLUME) { $env:FAIG_VOLUME } else { 'faig-deploy-data' }

# Mount the volume at the engine's own path for it. The generated Compose file has
# relative bind mounts, and these must resolve to the same path on the engine.
$root = docker volume inspect $volume --format '{{.Mountpoint}}'
if ($LASTEXITCODE -ne 0) { throw "Volume '$volume' not found. Run Initialize-Helper.ps1 first." }

$run = @('run', '--rm', '-i', '--group-add', '0',
         '-v', '/var/run/docker.sock:/var/run/docker.sock', '-v', "${volume}:$root")
if (-not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected) { $run += '-t' }

# Join the stack's network once it exists, so the CLI can probe container addresses.
if (docker network ls --quiet --filter 'name=^fortiaigate_default$') { $run += '--network', 'fortiaigate_default' }

if ($args.Count -gt 0 -and $args[0] -eq 'compose') {
    $rest = @($args | Select-Object -Skip 1)
    docker @run -w "$root/faig_deployment_assistant_data/deployment" $image ./compose.sh @rest
} else {
    docker @run -w $root $image ./deploy-docker-compose.sh @args
}
exit $LASTEXITCODE
