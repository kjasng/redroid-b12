param([string]$Adb = 'D:\Android\Sdk\platform-tools\adb.exe')
$ErrorActionPreference = 'Stop'
& $Adb connect 127.0.0.1:5555
if ($LASTEXITCODE -ne 0) { throw 'ADB connection failed' }
$expected = [ordered]@{
    'sys.boot_completed' = '1'
    'ro.build.version.release' = '12'
    'ro.build.version.sdk' = '31'
    'ro.product.model' = 'PFTM20'
    'ro.product.manufacturer' = 'OPPO'
    'ro.product.brand' = 'OPPO'
    'ro.build.fingerprint' = 'OPPO/PFTM20/OP526D:12/SP1A.210812.016/S.202211152236:user/release-keys'
}
foreach ($property in $expected.Keys) {
    $value = (& $Adb -s 127.0.0.1:5555 shell getprop $property | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $value -ne $expected[$property]) {
        throw "$property expected '$($expected[$property])', got '$value'"
    }
    Write-Host "$property = $value"
}
& $Adb -s 127.0.0.1:5555 shell wm size
& $Adb -s 127.0.0.1:5555 shell wm density
& $Adb -s 127.0.0.1:5555 shell getprop ro.product.cpu.abilist
& $Adb -s 127.0.0.1:5555 shell getprop ro.dalvik.vm.native.bridge
