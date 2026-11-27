function Get-PhoneProfiles {
    return Get-Content -Raw "$PSScriptRoot\profiles.json" | ConvertFrom-Json
}
function Get-PhoneProfile($Device) {
    $key = if ($Device.Profile) { $Device.Profile } else { 'b12' }
    $profile = (Get-PhoneProfiles).PSObject.Properties[$key]
    if (-not $profile) { throw 'Unknown device profile.' }
    return $profile.Value
}
function Get-PhoneDevices {
    if (-not (Test-Path "$PSScriptRoot\devices\.b12-deleted")) {
        [pscustomobject]@{ Name = 'redroid-b12'; Project = 'redroid-b12'; Port = 5555; ProxyPath = "$PSScriptRoot\proxy\config.json" }
    }
    Get-ChildItem "$PSScriptRoot\devices\*\device.json" -ErrorAction SilentlyContinue | ForEach-Object {
        Get-Content -Raw $_.FullName | ConvertFrom-Json
    }
}
function Set-PhoneDevice([string]$Name = 'redroid-b12') {
    $device = @(Get-PhoneDevices | Where-Object Name -eq $Name)
    if ($device.Count -ne 1) { throw 'Select a saved device first.' }
    $env:PHONE_NAME = $device[0].Name
    $env:PHONE_PROJECT = $device[0].Project
    $env:PHONE_PORT = [string]$device[0].Port
    $env:PHONE_PROXY_PATH = $device[0].ProxyPath.Replace('\', '/')
    $profile = Get-PhoneProfile $device[0]
    $env:PHONE_IMAGE = $profile.Image
    $env:PHONE_DOCKERFILE = $profile.Dockerfile
    return $device[0]
}
function New-PhoneDevice([string]$Name, $Config, [string]$Profile = 'b12') {
    $null = Get-PhoneProfile ([pscustomobject]@{ Profile = $Profile })
    if ($Name -cnotmatch '^[a-z][a-z0-9-]{0,39}$' -or $Name.EndsWith('-proxy')) {
        throw 'Use 1-40 lowercase letters, numbers or hyphens, starting with a letter. The suffix -proxy is reserved.'
    }
    $proxy = @($Config.outbounds | Where-Object tag -eq 'upstream')
    if ($proxy.Count -ne 1 -or $proxy[0].type -ne 'socks' -or [uri]::CheckHostName($proxy[0].server) -notin @('IPv4', 'Dns') -or $proxy[0].server_port -lt 1 -or $proxy[0].server_port -gt 65535) {
        throw 'A SOCKS5 proxy server and valid port are required.'
    }
    $mutex = New-Object Threading.Mutex($false, 'Local\RedroidB12Create')
    if (-not $mutex.WaitOne(0)) { $mutex.Dispose(); throw 'Another device is being created. Try again.' }
    try {
        $devices = @(Get-PhoneDevices)
        $directory = "$PSScriptRoot\devices\$Name"
        if ($Name -in $devices.Name -or (Test-Path $directory)) { throw 'That device name already exists.' }
        $usedPorts = @($devices.Port) + @([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | ForEach-Object Port)
        $port = 5556
        while ($port -in $usedPorts) { $port++ }
        if ($port -gt 65535) { throw 'No available ADB port.' }
        $null = New-Item -ItemType Directory -Path $directory -Force
        $device = [pscustomobject]@{ Name = $Name; Project = "phone-$Name"; Port = $port; ProxyPath = "$directory\proxy.json"; Profile = $Profile }
        try {
            [IO.File]::WriteAllText($device.ProxyPath, ($Config | ConvertTo-Json -Depth 30), (New-Object Text.UTF8Encoding($false)))
            [IO.File]::WriteAllText("$directory\device.json", ($device | ConvertTo-Json), (New-Object Text.UTF8Encoding($false)))
        } catch { Remove-Item $directory -Recurse -Force; throw }
        return $device
    } finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
}
