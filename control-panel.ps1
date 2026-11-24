param([switch]$SmokeTest, [switch]$VerifyRefresh)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
. "$PSScriptRoot\proxy-settings.ps1"
. "$PSScriptRoot\log-reader.ps1"
. "$PSScriptRoot\devices.ps1"

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Local B-12 | Android Control Panel'
$form.Size = New-Object System.Drawing.Size(820, 700)
$form.MinimumSize = New-Object System.Drawing.Size(820, 700)
$form.StartPosition = 'CenterScreen'
$form.BackColor = [System.Drawing.Color]::FromArgb(19, 24, 35)
$form.ForeColor = [System.Drawing.Color]::FromArgb(230, 235, 245)
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

function Add-Label($text, $x, $y, $width, $height) {
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $text
    $label.SetBounds($x, $y, $width, $height)
    $form.Controls.Add($label)
    return $label
}
$title = Add-Label 'LOCAL B-12' 26 22 730 40
$title.Font = New-Object System.Drawing.Font('Segoe UI', 23, [System.Drawing.FontStyle]::Bold)
$null = Add-Label 'Android 12  /  OPPO PFTM20  /  Play Store + SOCKS5' 28 70 730 26
$script:status = Add-Label 'Ready' 28 110 730 30
$script:status.ForeColor = [System.Drawing.Color]::FromArgb(93, 216, 179)

$qualityLabel = Add-Label 'Display' 28 159 70 26
$quality = New-Object System.Windows.Forms.ComboBox
$quality.DropDownStyle = 'DropDownList'
$quality.SetBounds(104, 155, 260, 30)
$null = $quality.Items.AddRange(@('Performance - 720p', 'Original profile - 1080p'))
$quality.SelectedIndex = 0
$form.Controls.Add($quality)
$audio = New-Object System.Windows.Forms.CheckBox
$audio.Text = 'Audio (AAC)'
$audio.Checked = $true
$audio.SetBounds(396, 156, 190, 28)
$form.Controls.Add($audio)

$script:buttons = @()
function Add-Button($text, $x, $action) {
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $text
    $button.SetBounds($x, 207, 174, 48)
    $button.FlatStyle = 'Flat'
    $button.BackColor = [System.Drawing.Color]::FromArgb(38, 49, 68)
    $button.Tag = $action
    $button.Add_Click({ Start-Action $this.Tag })
    $form.Controls.Add($button)
    $script:buttons += $button
    return $button
}
$null = Add-Button 'Create' 28 'Create'
$start = Add-Button 'Start / Open' 218 'Start'
$start.BackColor = [System.Drawing.Color]::FromArgb(20, 113, 100)
$null = Add-Button 'Close window' 408 'Close'
$null = Add-Button 'Shutdown' 598 'Shutdown'
$null = Add-Label 'Select a device below. Create adds a new phone with its own name and proxy.' 28 270 744 24
$null = Add-Label 'Shutdown stops Android and Docker Desktop, including its other containers.' 28 296 744 24

$deviceTable = New-Object System.Windows.Forms.DataGridView
$deviceTable.SetBounds(28, 377, 744, 220)
$deviceTable.Anchor = 'Top, Bottom, Left, Right'
$deviceTable.ReadOnly = $true
$deviceTable.AllowUserToAddRows = $false
$deviceTable.AllowUserToDeleteRows = $false
$deviceTable.AllowUserToResizeRows = $false
$deviceTable.RowHeadersVisible = $false
$deviceTable.AutoSizeColumnsMode = 'Fill'
$deviceTable.SelectionMode = 'FullRowSelect'
$deviceTable.MultiSelect = $false
$deviceTable.BackgroundColor = [System.Drawing.Color]::FromArgb(12, 16, 24)
$deviceTable.DefaultCellStyle.BackColor = $form.BackColor
$deviceTable.DefaultCellStyle.ForeColor = $form.ForeColor
$deviceTable.DefaultCellStyle.SelectionBackColor = [System.Drawing.Color]::FromArgb(20, 113, 100)
$deviceTable.EnableHeadersVisualStyles = $false
$deviceTable.ColumnHeadersDefaultCellStyle.BackColor = [System.Drawing.Color]::FromArgb(38, 49, 68)
$deviceTable.ColumnHeadersDefaultCellStyle.ForeColor = $form.ForeColor
foreach ($column in @('Name', 'Type', 'Proxy')) { $null = $deviceTable.Columns.Add($column, $column) }
$deviceTable.Columns['Proxy'].ToolTipText = 'Saved SOCKS5 endpoint. Changes apply on the next Start.'
$form.Controls.Add($deviceTable)
$refresh = New-Object System.Windows.Forms.Button
$refresh.Text = 'Refresh status'
$refresh.SetBounds(28, 610, 150, 32)
$refresh.Anchor = 'Bottom, Left'
$refresh.Add_Click({ Start-Action 'Status' })
$form.Controls.Add($refresh)
$script:buttons += $refresh
$proxySettings = New-Object System.Windows.Forms.Button
$proxySettings.Text = 'Proxy settings *'
$proxySettings.SetBounds(28, 330, 180, 32)
$proxySettings.Add_Click({
    try {
        $null = Set-PhoneDevice (Get-SelectedDevice)
        $null = Show-ProxySettings
        Start-Action 'Status'
    } catch { $script:status.Text = $_.Exception.Message }
})
$form.Controls.Add($proxySettings)
$proxyTest = New-Object System.Windows.Forms.Button
$proxyTest.Text = 'Test proxy'
$proxyTest.SetBounds(226, 330, 160, 32)
$proxyTest.Add_Click({ Start-Action 'TestProxy' })
$form.Controls.Add($proxyTest)
$chrome = New-Object System.Windows.Forms.Button
$chrome.Text = 'Open Chrome'
$chrome.SetBounds(404, 330, 180, 32)
$chrome.Add_Click({ Start-Action 'Chrome' })
$form.Controls.Add($chrome)
$script:buttons += @($proxySettings, $proxyTest, $chrome)
$apps = New-Object System.Windows.Forms.Button
$apps.Text = 'Apps / Install'
$apps.SetBounds(600, 330, 172, 32)
$apps.Add_Click({
    try {
        $name = Get-SelectedDevice
        $null = Set-PhoneDevice $name
        Start-Process powershell.exe -ArgumentList "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSScriptRoot\apps-panel.ps1`" -DeviceName $name"
    } catch { $script:status.Text = $_.Exception.Message }
})
$form.Controls.Add($apps)
$script:buttons += $apps
$footer = Add-Label 'Closing this control panel leaves the phone and Docker running.' 196 616 580 26
$footer.Anchor = 'Bottom, Left'
$script:job = $null
$script:runDirectory = Join-Path $env:LOCALAPPDATA 'RedroidB12\logs'
$null = New-Item -ItemType Directory -Path $script:runDirectory -Force

function Get-SelectedDevice {
    if (-not $deviceTable.CurrentRow) { throw 'Select a device from the table first.' }
    return [string]$deviceTable.CurrentRow.Cells['Name'].Value
}
function Start-Action([string]$action) {
    if ($script:job) { return }
    try {
        $name = 'redroid-b12'
        if ($action -eq 'Create') {
            $name = Show-ProxySettings -NewDevice
            if (-not $name) { return }
        } elseif ($action -notin @('Status', 'Shutdown')) {
            $name = Get-SelectedDevice
            $null = Set-PhoneDevice $name
        }
    } catch { $script:status.Text = $_.Exception.Message; return }
    $script:status.Text = "$action in progress..."
    foreach ($button in $script:buttons) { $button.Enabled = $false }
    $quality.Enabled = $false
    $audio.Enabled = $false
    $deviceTable.Enabled = $false
    $id = [Guid]::NewGuid().ToString('N')
    $out = Join-Path $script:runDirectory "$id.out.log"
    $err = Join-Path $script:runDirectory "$id.err.log"
    $snapshotPath = Join-Path $script:runDirectory "$id.devices.json"
    $mode = if ($quality.SelectedIndex -eq 0) { 'fast' } else { 'full' }
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\control-action.ps1`" -Action $action -Quality $mode -DeviceName $name"
    if (-not $audio.Checked) { $arguments += ' -NoAudio' }
    if ($action -eq 'Status') { $arguments += " -StatusFile `"$snapshotPath`"" }
    try {
        $process = Start-Process powershell.exe -ArgumentList $arguments -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
        # Retain the native handle while the worker is alive. Windows PowerShell
        # can otherwise return a null ExitCode after the process has exited.
        $null = $process.Handle
        $script:job = @{ Process = $process; Out = $out; Err = $err; Action = $action; Logs = @{}; Snapshot = $snapshotPath }
    } catch {
        $script:status.Text = 'Could not start action'
        $script:status.Text = $_.Exception.Message
        foreach ($button in $script:buttons) { $button.Enabled = $true }
        $quality.Enabled = $true
        $audio.Enabled = $true
        $deviceTable.Enabled = $true
    }
}
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 500
$timer.Add_Tick({
    if (-not $script:job) { return }
    if ($script:job.Process.HasExited) {
        $script:job.Process.WaitForExit()
        $finishedAction = $script:job.Action
        $succeeded = $script:job.Process.ExitCode -eq 0
        if ($script:job.Process.ExitCode -eq 0) {
            $script:status.Text = switch ($script:job.Action) {
                'Create' { 'Phone created / ready to start' }
                'Start' { 'Phone running - viewer opened' }
                'Close' { 'Viewer closed - Docker state unchanged' }
                'Shutdown' { 'Android and Docker Desktop stopped' }
                'TestProxy' { 'Proxy connection successful' }
                'Chrome' { 'Chrome launch requested' }
                default { 'Status refreshed' }
            }
            if ($finishedAction -eq 'Status') {
                try {
                    $snapshot = Get-Content -Raw $script:job.Snapshot | ConvertFrom-Json
                    $selected = if ($deviceTable.CurrentRow) { $deviceTable.CurrentRow.Cells['Name'].Value } else { '' }
                    $deviceTable.Rows.Clear()
                    foreach ($device in $snapshot.Devices) {
                        $index = $deviceTable.Rows.Add([string]$device.Name, [string]$device.Type, [string]$device.Proxy)
                        if ($device.Name -eq $selected) { $deviceTable.CurrentCell = $deviceTable.Rows[$index].Cells[0] }
                    }
                    $script:status.Text = $snapshot.Message
                } catch {
                    $script:status.Text = "Could not refresh device list: $($_.Exception.Message)"
                }
            }
        } else {
            $script:status.Text = "$finishedAction failed. Check device and proxy settings."
            $output = Read-SharedLog $script:job.Out
            $errorLine = @($output -split '\r?\n' | Where-Object { $_ -like 'ERROR:*' }) | Select-Object -Last 1
            if ($errorLine) { $script:status.Text = $errorLine }
        }
        $script:job.Process.Dispose()
        $script:job = $null
        foreach ($button in $script:buttons) { $button.Enabled = $true }
        $quality.Enabled = $true
        $audio.Enabled = $true
        $deviceTable.Enabled = $true
        if ($VerifyRefresh -and $finishedAction -eq 'Status') {
            Write-Host "Refresh result: $($script:status.Text)"
            Write-Host "Device rows: $($deviceTable.Rows.Count)"
            foreach ($row in $deviceTable.Rows) { Write-Host "Device: $($row.Cells['Name'].Value)" }
            $script:refreshPassed = $succeeded -and $deviceTable.Rows.Count -gt 0
            $form.Close()
        }
        if ($succeeded -and $finishedAction -in @('Create', 'Start', 'Shutdown')) { Start-Action 'Status' }
    }
})
$form.Add_FormClosing({
    if ($script:job) {
        $_.Cancel = $true
        $script:status.Text = 'Wait for the current action to finish before closing this panel.'
    }
})
$form.Add_Shown({ Start-Action 'Status' })
if ($SmokeTest) {
    Write-Output "GUI constructed successfully: $($form.Controls.Count) controls."
    $form.Dispose()
    $timer.Dispose()
    exit 0
}
$timer.Start()
try { [System.Windows.Forms.Application]::Run($form) }
finally { $timer.Stop(); $timer.Dispose(); $form.Dispose() }
if ($VerifyRefresh -and -not $script:refreshPassed) { exit 1 }
