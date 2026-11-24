param(
    [ValidateSet('fast', 'full')][string]$Quality = 'fast',
    [switch]$NoAudio,
    [int]$TestSeconds = 0,
    [switch]$DetachViewer,
    [string]$DeviceName = 'redroid-b12'
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
. "$PSScriptRoot\devices.ps1"
$device = Set-PhoneDevice $DeviceName
$serial = "127.0.0.1:$($device.Port)"
. "$PSScriptRoot\proxy-settings.ps1"
Test-PhoneProxy
$env:ADB = 'D:\Android\Sdk\platform-tools\adb.exe'
$scrcpy = Get-Command scrcpy -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $scrcpy) {
    $scrcpy = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Genymobile.scrcpy_*\scrcpy-win64-*\scrcpy.exe" | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $scrcpy) { throw 'Install scrcpy with: winget install --id Genymobile.scrcpy --exact' }
docker compose up -d --wait --wait-timeout 240
if ($LASTEXITCODE) { throw 'Android startup failed' }
docker compose restart proxy
if ($LASTEXITCODE) { throw 'Proxy restart failed' }
docker compose up -d --wait --wait-timeout 60 proxy
if ($LASTEXITCODE) { throw 'Proxy is not healthy' }
# Docker restarts leave stale TCP transports in the Windows ADB server.
& $env:ADB disconnect $serial | Out-Null
& $env:ADB connect $serial
if ($LASTEXITCODE) { throw 'ADB connection failed' }
$ready = $false
for ($attempt = 0; $attempt -lt 30; $attempt++) {
    $ErrorActionPreference = 'Continue'
    $state = & $env:ADB -s $serial get-state 2>$null
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -eq 0 -and $state -eq 'device') { $ready = $true; break }
    Start-Sleep -Seconds 1
}
if (-not $ready) { throw 'ADB is not ready; reconnect the phone and retry.' }
function Invoke-PhoneShell {
    & $env:ADB -s $serial shell @args
    if ($LASTEXITCODE) { throw "Android command failed: $($args -join ' ')" }
}
if ($Quality -eq 'fast') {
    Invoke-PhoneShell wm size 720x1280
    Invoke-PhoneShell wm density 320
} else {
    Invoke-PhoneShell wm size reset
    Invoke-PhoneShell wm density reset
}
foreach ($setting in @('window_animation_scale', 'transition_animation_scale', 'animator_duration_scale')) {
    Invoke-PhoneShell settings put global $setting 0.5
}
$options = @('-s', $serial, '--window-title', $DeviceName, '--max-fps=30', '--video-codec=h264', '--video-bit-rate=4M', '--video-buffer=0')
if ($Quality -eq 'fast') { $options += '--max-size=1280' }
if ($NoAudio) { $options += '--no-audio' } else { $options += '--audio-codec=aac' }
if ($TestSeconds -gt 0) { $options += @('--no-window', "--time-limit=$TestSeconds", "--record=$PSScriptRoot\scrcpy-performance-check.mp4") }
if ($DetachViewer) {
    # Start-Process on Windows needs explicit quoting for arguments containing spaces.
    $quoted = $options | ForEach-Object { '"' + $_ + '"' }
    $viewer = Start-Process -FilePath $scrcpy -ArgumentList $quoted -PassThru
    Write-Host "Opened phone window (PID $($viewer.Id))."
} else {
    & $scrcpy @options
    exit $LASTEXITCODE
}
