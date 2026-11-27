$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\devices.ps1"
$name = 'check-' + [Guid]::NewGuid().ToString('N').Substring(0, 10)
$config = Get-Content -Raw "$PSScriptRoot\proxy\config.template.json" | ConvertFrom-Json
$created = $false
try {
    $rejected = $false
    try { $null = New-PhoneDevice $name $config } catch { $rejected = $true }
    if (-not $rejected) { throw 'Missing proxy was accepted' }
    $config.outbounds[0].server = '127.0.0.1'
    $device = New-PhoneDevice $name $config
    $created = $true
    $rejected = $false
    try { $null = New-PhoneDevice $name $config } catch { $rejected = $true }
    if (-not $rejected) { throw 'Duplicate device name was accepted' }
    $null = Set-PhoneDevice $name
    $rendered = docker compose -f "$PSScriptRoot\compose.yaml" config --format json | ConvertFrom-Json
    if ($LASTEXITCODE) { throw 'Compose validation failed' }
    if ($rendered.services.android.container_name -ne $name -or $rendered.services.android.ports[0].published -eq '5555') { throw 'Device isolation failed' }
    if ($rendered.volumes.'android-data'.name -eq 'redroid-b12_android-data') { throw 'Data volume isolation failed' }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\control-action.ps1" -Action Create -DeviceName $name
    if ($LASTEXITCODE) { throw 'Device creation failed' }
    $jsonPath = "$PSScriptRoot\devices\$name\status.json"
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\control-action.ps1" -Action Status -StatusFile $jsonPath
    if ($LASTEXITCODE) { throw 'Status failed' }
    $snapshot = Get-Content -Raw $jsonPath | ConvertFrom-Json
    $row = @($snapshot.Devices | Where-Object Name -eq $name)
    if ($row.Count -ne 1 -or $row[0].Status -ne 'Stopped') { throw 'Created device status was not Stopped' }
    $otherContainers = @(docker ps -a --format '{{.Names}}' | Where-Object { $_ -notin @($name, "$name-proxy") })
    $otherRunning = @(docker ps --format '{{.Names}}')
    docker start $name | Out-Null
    if ($LASTEXITCODE) { throw 'Could not start shutdown test device' }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\control-action.ps1" -Action Shutdown -DeviceName $name
    if ($LASTEXITCODE) { throw 'Per-device shutdown failed' }
    if ((docker inspect --format '{{.State.Running}}' $name) -ne 'false') { throw 'Shutdown left device running' }
    $runningAfter = @(docker ps --format '{{.Names}}')
    if ($LASTEXITCODE) { throw 'Shutdown stopped Docker' }
    foreach ($other in $otherRunning) { if ($other -notin $runningAfter) { throw "Shutdown stopped another container: $other" } }
    Write-Output 'PASS: per-device shutdown preserves Docker and other running containers.'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\control-action.ps1" -Action Delete -DeviceName $name
    if ($LASTEXITCODE) { throw 'Device deletion failed' }
    $created = $false
    if ($name -in @(Get-PhoneDevices).Name -or (Test-Path "$PSScriptRoot\devices\$name")) { throw 'Deleted device is still saved' }
    $remaining = @(docker ps -a --format '{{.Names}}')
    if ($name -in $remaining -or "$name-proxy" -in $remaining) { throw 'Deleted containers remain' }
    if ($rendered.volumes.'android-data'.name -in @(docker volume ls --format '{{.Name}}')) { throw 'Deleted device data volume remains' }
    foreach ($other in $otherContainers) { if ($other -notin $remaining) { throw "Unrelated container removed: $other" } }
    Write-Output 'PASS: proxy validation, duplicate rejection, isolation, stopped status, deletion of containers/data/profile, unrelated containers preserved.'
} finally {
    if ($created) {
        $null = Set-PhoneDevice $name
        docker compose -f "$PSScriptRoot\compose.yaml" down --volumes
        Remove-Item "$PSScriptRoot\devices\$name" -Recurse -Force
    }
    $first = @(Get-PhoneDevices) | Select-Object -First 1
    if ($first) { $null = Set-PhoneDevice $first.Name }
}
