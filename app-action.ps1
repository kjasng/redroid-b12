param(
    [Parameter(Mandatory)][string]$DeviceName,
    [ValidateSet('List','Install','Open')][string]$Action,
    [string]$ResultFile,
    [string]$RequestFile,
    [string]$Package
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\devices.ps1"
try {
    $device = Set-PhoneDevice $DeviceName
    $adb = 'D:\Android\Sdk\platform-tools\adb.exe'
    $serial = "127.0.0.1:$($device.Port)"
    $state = & docker inspect --format '{{.State.Running}}' $DeviceName
    if ($LASTEXITCODE -or $state -ne 'true') { throw 'Start this device first.' }
    & $adb connect $serial | Out-Null
    if ($LASTEXITCODE) { throw 'Could not connect to the device.' }
    $ErrorActionPreference = 'Continue'
    $connection = & $adb -s $serial get-state 2>$null
    $ErrorActionPreference = 'Stop'
    if ($connection -ne 'device') {
        & $adb disconnect $serial | Out-Null
        & $adb connect $serial | Out-Null
        if ($LASTEXITCODE) { throw 'Could not reconnect to the device.' }
    }
    function Invoke-Adb([string[]]$Arguments) {
        $output = & $adb -s $serial @Arguments 2>&1
        if ($LASTEXITCODE) { throw ($output -join ' ') }
        return $output
    }
    switch ($Action) {
        'List' {
            $system = @(Invoke-Adb @('shell','pm','list','packages','-s') | ForEach-Object { $_ -replace '^package:', '' })
            $apps = @(Invoke-Adb @('shell','pm','list','packages') | ForEach-Object {
                $id = ($_ -replace '^package:', '').Trim()
                if ($id) { [pscustomobject]@{ Package = $id; Type = $(if ($id -in $system) { 'System' } else { 'Installed' }) } }
            } | Sort-Object Package)
            [IO.File]::WriteAllText($ResultFile, (ConvertTo-Json -InputObject $apps), (New-Object Text.UTF8Encoding($false)))
        }
        'Install' {
            $files = @(Get-Content -Raw $RequestFile | ConvertFrom-Json)
            if (-not $files.Count) { throw 'Choose an APK first.' }
            foreach ($file in $files) {
                if (-not (Test-Path -LiteralPath $file -PathType Leaf) -or [IO.Path]::GetExtension($file) -ne '.apk') { throw 'Select valid .apk files.' }
            }
            # Multiple APKs are the base and splits of ONE application.
            $command = if ($files.Count -eq 1) { 'install' } else { 'install-multiple' }
            $output = Invoke-Adb (@($command, '-r') + $files)
            if (($output -join ' ') -notmatch '\bSuccess\b') { throw 'Android did not confirm installation.' }
            Write-Output 'Installation complete.'
        }
        'Open' {
            if ($Package -notmatch '^[a-zA-Z0-9_]+(\.[a-zA-Z0-9_]+)+$') { throw 'Select an application.' }
            $output = Invoke-Adb @('shell','am','start','-W','-a','android.intent.action.MAIN','-c','android.intent.category.LAUNCHER','-p',$Package)
            if (($output -join ' ') -match 'Error:|Exception') { throw 'This package has no launchable activity or could not open.' }
            Start-Sleep -Seconds 3
            $pidOutput = & $adb -s $serial shell pidof $Package
            if (-not $pidOutput) { throw 'The application closed immediately. It may be incompatible with this Android image.' }
            Write-Output 'Application opened.'
        }
    }
    exit 0
} catch { Write-Output "ERROR: $($_.Exception.Message)"; exit 1 }
