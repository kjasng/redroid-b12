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
    $profile = Get-PhoneProfile $device
    $fastSize = if ($profile.FastSize) { $profile.FastSize } else { '720x1280' }
    $fastDensity = if ($profile.FastDensity) { $profile.FastDensity } else { '320' }
    Invoke-PhoneShell wm size $fastSize
    Invoke-PhoneShell wm density $fastDensity
} else {
    Invoke-PhoneShell wm size reset
    Invoke-PhoneShell wm density reset
}
foreach ($setting in @('window_animation_scale', 'transition_animation_scale', 'animator_duration_scale')) {
    Invoke-PhoneShell settings put global $setting 0.5
}
$options = @('-s', $serial, '--window-title', $DeviceName, '--max-fps=30', '--video-codec=h264', '--video-bit-rate=4M', '--video-buffer=0', '--keyboard=sdk', '--mouse=sdk')
if ($Quality -eq 'fast') { $options += "--max-size=$(($fastSize -split 'x')[1])" }
if ($NoAudio) { $options += '--no-audio' } else { $options += '--audio-codec=aac' }
if ($TestSeconds -gt 0) { $options += @('--no-window', "--time-limit=$TestSeconds", "--record=$PSScriptRoot\scrcpy-performance-check.mp4") }
if ($DetachViewer) {
    # Start-Process on Windows needs explicit quoting for arguments containing spaces.
    $quoted = $options | ForEach-Object { '"' + $_ + '"' }
    $logDirectory = Join-Path $env:LOCALAPPDATA 'RedroidB12\logs'
    $null = New-Item -ItemType Directory -Force $logDirectory
    $log = Join-Path $logDirectory ("scrcpy-$DeviceName-" + [Guid]::NewGuid().ToString('N'))
    $viewer = Start-Process -FilePath $scrcpy -ArgumentList $quoted -WindowStyle Hidden -PassThru -RedirectStandardOutput "$log.out.log" -RedirectStandardError "$log.err.log"
    $null = $viewer.Handle
    $deadline = (Get-Date).AddSeconds(20)
    do {
        $viewer.Refresh()
        if ($viewer.HasExited) {
            $detail = Get-Content "$log.err.log" -Raw -ErrorAction SilentlyContinue
            throw "Phone viewer exited before opening. $detail"
        }
        if ($viewer.MainWindowHandle -ne [IntPtr]::Zero) { break }
        Start-Sleep -Milliseconds 200
    } while ((Get-Date) -lt $deadline)
    if ($viewer.MainWindowHandle -eq [IntPtr]::Zero) { $viewer.Kill(); throw "Phone viewer did not open. See $log.err.log" }
    Start-Process powershell.exe -WindowStyle Hidden -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -File `"$PSScriptRoot\viewer-toolbar.ps1`" -DeviceName $DeviceName -ViewerProcessId $($viewer.Id)"
    Write-Host "Opened phone window (PID $($viewer.Id))."
} else {
    & $scrcpy @options
    exit $LASTEXITCODE
}
