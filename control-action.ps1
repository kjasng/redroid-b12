param(
    [Parameter(Mandatory)][ValidateSet('Create','Start','Close','Shutdown','Status','TestProxy','Chrome')][string]$Action,
    [ValidateSet('fast','full')][string]$Quality = 'fast',
    [switch]$NoAudio,
    [string]$StatusFile,
    [string]$DeviceName = 'redroid-b12'
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
. "$PSScriptRoot\proxy-settings.ps1"
. "$PSScriptRoot\devices.ps1"

function Invoke-Docker {
    param([string[]]$Arguments)
    & docker @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Docker command failed: docker $($Arguments -join ' ')" }
}
function Test-Docker {
    # Windows PowerShell treats native stderr as errors; an offline engine is expected.
    $ErrorActionPreference = 'Continue'
    & docker info --format '{{.ServerVersion}}' 2>$null | Out-Null
    return ($LASTEXITCODE -eq 0)
}
function Ensure-Docker {
    if (-not (Test-Docker)) {
        Write-Host 'Starting Docker Desktop...'
        Invoke-Docker @('desktop','start')
    }
    $containers = & docker ps -a --format '{{.Names}}'
    if ($LASTEXITCODE) { throw 'Could not check existing device names.' }
    foreach ($name in @($DeviceName, "$DeviceName-proxy")) {
        if ($name -in $containers) {
            $existing = (& docker inspect $name | ConvertFrom-Json)[0]
            if ($existing.Config.Labels.'com.docker.compose.project' -ne $device.Project) { throw 'That Docker container name is already in use by another project.' }
        }
    }
}
function Close-Viewer {
    # Only close scrcpy processes for this phone, including those opened manually.
    $viewers = Get-CimInstance Win32_Process -Filter "Name = 'scrcpy.exe'" |
        Where-Object { $_.CommandLine -match ('127\.0\.0\.1:' + $device.Port + '(?:\s|"|$)') }
    foreach ($viewer in $viewers) {
        Stop-Process -Id $viewer.ProcessId -ErrorAction SilentlyContinue
    }
    Write-Host 'Phone window closed. Android and Docker keep running.'
}
try {
    $device = Set-PhoneDevice $DeviceName
    switch ($Action) {
        'Create' {
            $null = Get-PhoneProxy
            Ensure-Docker
            Invoke-Docker @('compose','create','--no-recreate')
            Write-Host 'Phone containers and persistent storage are ready. Existing data is preserved.'
        }
        'Start' {
            Ensure-Docker
            Close-Viewer
            & "$PSScriptRoot\phone.ps1" -Quality $Quality -NoAudio:$NoAudio -DetachViewer -DeviceName $DeviceName
            Write-Host 'Android and proxy are healthy. Phone window opened.'
        }
        'Close' { Close-Viewer }
        'TestProxy' { Test-PhoneProxy }
        'Chrome' {
            Ensure-Docker
            $installed = & docker exec $DeviceName pm path com.android.chrome
            if ($LASTEXITCODE -ne 0) { throw 'Start the phone first.' }
            if ($installed) {
                & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\app-action.ps1" -DeviceName $DeviceName -Action Open -Package com.android.chrome
                if ($LASTEXITCODE) { throw 'Chrome could not stay open. Use Apps / Install to check or reinstall it.' }
            } else {
                throw 'Chrome is missing from this container. Rebuild the Chrome-enabled image and recreate the phone container.'
            }
        }
        'Shutdown' {
            $running = Test-Docker
            foreach ($saved in @(Get-PhoneDevices)) {
                $device = Set-PhoneDevice $saved.Name
                Close-Viewer
                if ($running) { Invoke-Docker @('compose','stop') }
            }
            Invoke-Docker @('desktop','stop')
            Write-Host 'Android stopped and Docker Desktop shut down. Phone data is saved.'
        }
        'Status' {
            $devices = @()
            $message = 'Docker engine is stopped or unavailable.'
            $dockerRunning = Test-Docker
            if ($dockerRunning) {
                $message = 'Docker engine is running.'
            }
            $devices = @(foreach ($saved in @(Get-PhoneDevices)) {
                $null = Set-PhoneDevice $saved.Name
                $proxyAddress = 'Not configured'
                try {
                    $proxy = Get-PhoneProxy
                    $proxyAddress = "SOCKS5 $($proxy.server):$($proxy.server_port)"
                } catch { }
                        [pscustomobject]@{
                            Name = $saved.Name
                            Type = 'Android 12 / OPPO PFTM20'
                            Proxy = $proxyAddress
                        }
            })
            if ($dockerRunning) {
                $rows = & docker ps -a --format '{{json .}}'
                if ($LASTEXITCODE) { throw 'Could not discover Docker devices.' }
                foreach ($line in $rows) {
                    $container = $line | ConvertFrom-Json
                    if ($container.Names -in $devices.Name) { continue }
                    if ($container.Command -match '^"?/init(?:\s|"|$)' -or $container.Labels -match 'com.docker.compose.service=android(?:,|$)') {
                        $devices += [pscustomobject]@{ Name = $container.Names; Type = 'Android (existing Docker)'; Proxy = 'Not configured in this panel' }
                    }
                }
            }
            if ($StatusFile) {
                $snapshot = @{ Message = $message; Devices = $devices } | ConvertTo-Json -Depth 5
                [IO.File]::WriteAllText($StatusFile, $snapshot, (New-Object Text.UTF8Encoding($false)))
            } else {
                Write-Host $message
                $devices | Format-Table Name, Type, Proxy -AutoSize
            }
        }
    }
    exit 0
} catch {
    Write-Output "ERROR: $($_.Exception.Message)"
    exit 1
}
