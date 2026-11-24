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
    if ($name -notin $snapshot.Devices.Name -or 'redroid-b12' -notin $snapshot.Devices.Name) { throw 'Existing/new device listing failed' }
    Write-Output 'PASS: required proxy, duplicate rejection, unique port/storage, container creation and device listing.'
} finally {
    if ($created) {
        $null = Set-PhoneDevice $name
        docker compose -f "$PSScriptRoot\compose.yaml" down --volumes
        Remove-Item "$PSScriptRoot\devices\$name" -Recurse -Force
    }
    $null = Set-PhoneDevice 'redroid-b12'
}
