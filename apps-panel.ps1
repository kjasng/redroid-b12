param([string]$DeviceName = 'redroid-b12', [switch]$SmokeTest, [switch]$VerifyList,
    [ValidateSet('List','InstallApk','Chrome','Gmail')][string]$InitialAction = 'List')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
. "$PSScriptRoot\log-reader.ps1"
[Windows.Forms.Application]::EnableVisualStyles()
$window = New-Object Windows.Forms.Form
$window.Text = "Apps / Install - $DeviceName"
$window.Size = New-Object Drawing.Size(760, 580)
$window.MinimumSize = $window.Size
$window.StartPosition = 'CenterScreen'
$window.Font = New-Object Drawing.Font('Segoe UI', 10)
$label = New-Object Windows.Forms.Label
$label.SetBounds(20, 15, 700, 45)
$label.Text = "Device: $DeviceName - installed packages and manual APK installation"
$window.Controls.Add($label)
$grid = New-Object Windows.Forms.DataGridView
$grid.SetBounds(20, 65, 700, 340)
$grid.Anchor = 'Top, Bottom, Left, Right'
$grid.ReadOnly = $true
$grid.AllowUserToAddRows = $false
$grid.RowHeadersVisible = $false
$grid.AutoSizeColumnsMode = 'Fill'
$grid.SelectionMode = 'FullRowSelect'
$grid.MultiSelect = $false
$null = $grid.Columns.Add('Package', 'Application / package')
$null = $grid.Columns.Add('Type', 'Type')
$grid.Columns[0].FillWeight = 80
$grid.Columns[1].FillWeight = 20
$window.Controls.Add($grid)
$script:appButtons = @()
function Add-AppButton($text, $x, $width, $handler) {
    $button = New-Object Windows.Forms.Button
    $button.Text = $text
    $button.SetBounds($x, 420, $width, 36)
    $button.Anchor = 'Bottom, Left'
    $button.Add_Click($handler)
    $window.Controls.Add($button)
    $script:appButtons += $button
}
Add-AppButton 'Refresh' 20 100 { Start-AppAction 'List' }
Add-AppButton 'Open selected' 130 140 {
    if ($grid.CurrentRow) { Start-AppAction 'Open' -Package $grid.CurrentRow.Cells[0].Value }
}
function Select-AppApk {
    $picker = New-Object Windows.Forms.OpenFileDialog
    $picker.Filter = 'Android APK (*.apk)|*.apk'
    $picker.Multiselect = $true
    $picker.Title = 'Select one APK, or the base and split APKs of one app'
    if ($picker.ShowDialog($window) -eq 'OK') { Start-AppAction 'Install' -Files $picker.FileNames }
    $picker.Dispose()
}
Add-AppButton 'Install APK...' 280 140 { Select-AppApk }
Add-AppButton 'Install Chrome' 430 140 { Start-AppAction 'Install' -Files @("$PSScriptRoot\apps\Chrome.apk") }
Add-AppButton 'Install Gmail' 580 140 { Start-AppAction 'Install' -Files @("$PSScriptRoot\apps\Gmail.apk") }
$status = New-Object Windows.Forms.Label
$status.SetBounds(20, 470, 700, 60)
$status.Anchor = 'Bottom, Left, Right'
$status.Text = 'Ready. Start the device before installing apps.'
$window.Controls.Add($status)
$script:appJob = $null
$directory = Join-Path $env:LOCALAPPDATA 'RedroidB12\logs'
$null = New-Item -ItemType Directory -Force $directory
function Start-AppAction($Action, [string[]]$Files, [string]$Package) {
    if ($script:appJob) { return }
    $id = Join-Path $directory ([Guid]::NewGuid().ToString('N'))
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\app-action.ps1`" -DeviceName $DeviceName -Action $Action -ResultFile `"$id.json`""
    try {
        if ($Files) {
            [IO.File]::WriteAllText("$id.request.json", (ConvertTo-Json -InputObject @($Files)), (New-Object Text.UTF8Encoding($false)))
            $arguments += " -RequestFile `"$id.request.json`""
        }
        if ($Package) { $arguments += " -Package $Package" }
        $process = Start-Process powershell.exe -ArgumentList $arguments -WindowStyle Hidden -RedirectStandardOutput "$id.out" -RedirectStandardError "$id.err" -PassThru
        $null = $process.Handle
        $script:appJob = @{ Process = $process; Id = $id; Action = $Action }
        foreach ($button in $script:appButtons) { $button.Enabled = $false }
        $status.Text = "$Action in progress..."
    } catch { $status.Text = $_.Exception.Message }
}
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 500
$timer.Add_Tick({
    if (-not $script:appJob -or -not $script:appJob.Process.HasExited) { return }
    $script:appJob.Process.WaitForExit()
    $action = $script:appJob.Action
    $ok = $script:appJob.Process.ExitCode -eq 0
    try {
        if (-not $ok) {
            $status.Text = (Read-SharedLog "$($script:appJob.Id).out").Trim()
            if (-not $status.Text) { $status.Text = 'Action failed. Start the device and retry.' }
        } elseif ($action -eq 'List') {
            $apps = Get-Content -Raw "$($script:appJob.Id).json" | ConvertFrom-Json
            $grid.Rows.Clear()
            foreach ($app in $apps) { $null = $grid.Rows.Add([string]$app.Package, [string]$app.Type) }
            $status.Text = "$($grid.Rows.Count) packages on $DeviceName."
        } else { $status.Text = "$action complete on $DeviceName." }
    } catch { $ok = $false; $status.Text = $_.Exception.Message }
    $script:appJob.Process.Dispose()
    $script:appJob = $null
    foreach ($button in $script:appButtons) { $button.Enabled = $true }
    if ($VerifyList) {
        Write-Host $status.Text
        $script:listPassed = $ok -and $grid.Rows.Count -gt 0
        $window.Close()
    } elseif ($ok -and $action -eq 'Install') { Start-AppAction 'List' }
})
$window.Add_Shown({
    switch ($InitialAction) {
        'InstallApk' { Select-AppApk; if (-not $script:appJob) { Start-AppAction 'List' } }
        'Chrome' { Start-AppAction 'Install' -Files @("$PSScriptRoot\apps\Chrome.apk") }
        'Gmail' { Start-AppAction 'Install' -Files @("$PSScriptRoot\apps\Gmail.apk") }
        default { Start-AppAction 'List' }
    }
})
$window.Add_FormClosing({ if ($script:appJob) { $_.Cancel = $true; $status.Text = 'Wait for the current action to finish.' } })
if ($SmokeTest) { Write-Output 'Apps window constructed.'; $window.Dispose(); $timer.Dispose(); exit 0 }
$timer.Start()
try { [Windows.Forms.Application]::Run($window) }
finally { $timer.Dispose(); $window.Dispose() }
if ($VerifyList -and -not $script:listPassed) { exit 1 }
