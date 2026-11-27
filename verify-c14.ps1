param([string]$Container = 'global-c14-check')
$ErrorActionPreference = 'Stop'
$source = Get-Content -Raw "$PSScriptRoot\global-c14-source.json" | ConvertFrom-Json
foreach ($name in @('ro.build.version.release','ro.build.version.sdk','ro.build.fingerprint','ro.product.model','ro.product.manufacturer','ro.product.brand','ro.product.device','ro.product.name')) {
    $value = docker exec $Container getprop $name
    if ($LASTEXITCODE -or $value -ne $source.$name) { throw "Mismatch for ${name}: $value" }
    Write-Output "${name}=$value"
}
foreach ($dimension in @('size','density')) {
    $value = docker exec $Container wm $dimension
    if ($LASTEXITCODE -or $value -ne $source."wm_$dimension") { throw "Display mismatch: $value" }
    Write-Output $value
}
foreach ($package in @('com.android.chrome','com.android.vending','com.google.android.gms','com.google.android.gsf')) {
    $path = docker exec $Container pm path $package
    if ($LASTEXITCODE -or -not $path) { throw "Missing package $package" }
    Write-Output "Installed: $package"
}
docker exec $Container am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p com.android.chrome
Start-Sleep -Seconds 5
$chrome = docker exec $Container pidof com.android.chrome
if (-not $chrome) { throw 'Chrome exited during startup' }
Write-Output 'PASS: identity, display, Google core packages and Chrome startup.'
