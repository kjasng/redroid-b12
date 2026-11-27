param([switch]$SmokeTest, [switch]$VerifyRefresh, [switch]$VerifySelection, [string]$PreviewPath)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
if ($VerifySelection -or $VerifyRefresh) {
    [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::ThrowException)
}
. "$PSScriptRoot\proxy-settings.ps1"
. "$PSScriptRoot\log-reader.ps1"
. "$PSScriptRoot\devices.ps1"

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Android Device Manager'
$form.Size = New-Object System.Drawing.Size(1180, 720)
$form.MinimumSize = New-Object System.Drawing.Size(1000, 580)
$form.StartPosition = 'CenterScreen'
$form.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#F7F9FD')
$form.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('#43536C')
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

function Add-Label($text, $x, $y, $width, $height) {
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $text
    $label.SetBounds($x, $y, $width, $height)
    $form.Controls.Add($label)
    return $label
}
$title = Add-Label 'Devices' 26 22 400 40
$title.Font = New-Object System.Drawing.Font('Segoe UI', 23, [System.Drawing.FontStyle]::Bold)
$null = Add-Label 'Your Android workspace  /  720p + audio' 28 68 600 26
$script:status = Add-Label 'Ready' 28 146 1085 26
$script:status.Anchor = 'Top, Left, Right'
$script:status.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('#64748B')

$script:buttons = @()
function Add-Button($text, $x, $action) {
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $text
    $button.SetBounds($x, 103, 160, 34)
    $button.FlatStyle = 'Flat'
    $button.BackColor = [System.Drawing.Color]::White
    $button.FlatAppearance.BorderColor = [System.Drawing.ColorTranslator]::FromHtml('#DCE4F2')
    $button.Cursor = [System.Windows.Forms.Cursors]::Hand
    $button.Tag = $action
    $button.Add_Click({ Start-Action $this.Tag })
    $form.Controls.Add($button)
    $script:buttons += $button
    return $button
}
$create = Add-Button '+ Create device' 28 'Create'
$create.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#356DFF')
$create.ForeColor = [System.Drawing.Color]::White
$null = Add-Button 'Refresh' 200 'Status'
$selectAll = Add-Button 'Select all' 372 'SelectAll'
$clearSelection = Add-Button 'Clear selection' 544 'ClearSelection'
$bulkButton = Add-Button 'Selected actions' 716 'BulkMenu'
$bulkMenu = New-Object System.Windows.Forms.ContextMenuStrip
foreach ($entry in @(@('Open selected', 'Start'), @('Close selected viewers', 'Close'), @('Shutdown selected', 'Shutdown'), @('Delete selected', 'Delete'))) {
    $item = $bulkMenu.Items.Add($entry[0])
    $item.Tag = $entry[1]
    $item.Add_Click({ Start-BulkAction $this.Tag })
}
$script:checkedDevices = @{}
$script:batch = $null

$deviceTable = New-Object System.Windows.Forms.DataGridView
$deviceTable.SetBounds(28, 186, 1105, 421)
$deviceTable.Anchor = 'Top, Bottom, Left, Right'
$deviceTable.ReadOnly = $false
$deviceTable.AllowUserToAddRows = $false
$deviceTable.AllowUserToDeleteRows = $false
$deviceTable.AllowUserToResizeRows = $false
$deviceTable.RowHeadersVisible = $false
$deviceTable.AutoSizeColumnsMode = 'Fill'
$deviceTable.SelectionMode = 'FullRowSelect'
$deviceTable.MultiSelect = $true
$deviceTable.BackgroundColor = $form.BackColor
$deviceTable.BorderStyle = 'None'
$deviceTable.CellBorderStyle = 'SingleHorizontal'
$deviceTable.GridColor = [System.Drawing.ColorTranslator]::FromHtml('#EDF1F7')
$deviceTable.ColumnHeadersBorderStyle = 'None'
$deviceTable.ColumnHeadersHeight = 42
$deviceTable.ColumnHeadersHeightSizeMode = 'DisableResizing'
$deviceTable.RowTemplate.Height = 58
$deviceTable.DefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(8, 0, 8, 0)
$deviceTable.DefaultCellStyle.BackColor = $form.BackColor
$deviceTable.DefaultCellStyle.ForeColor = $form.ForeColor
$deviceTable.DefaultCellStyle.SelectionBackColor = [System.Drawing.ColorTranslator]::FromHtml('#EAF0FF')
$deviceTable.DefaultCellStyle.SelectionForeColor = $form.ForeColor
$deviceTable.EnableHeadersVisualStyles = $false
$deviceTable.ColumnHeadersDefaultCellStyle.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#EDF2FC')
$deviceTable.ColumnHeadersDefaultCellStyle.ForeColor = $form.ForeColor
$checkColumn = New-Object System.Windows.Forms.DataGridViewCheckBoxColumn
$checkColumn.Name = 'Selected'
$checkColumn.HeaderText = 'All'
$checkColumn.AutoSizeMode = 'None'
$checkColumn.Width = 45
$checkColumn.SortMode = 'NotSortable'
$checkColumn.ReadOnly = $true
$checkColumn.DefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(0)
$null = $deviceTable.Columns.Add($checkColumn)
foreach ($column in @('Name', 'Proxy', 'Type', 'Status')) {
    $null = $deviceTable.Columns.Add($column, $column)
    $deviceTable.Columns[$column].ReadOnly = $true
}
$deviceTable.Columns['Name'].FillWeight = 115
$deviceTable.Columns['Proxy'].HeaderText = 'Proxy IP'
$deviceTable.Columns['Proxy'].FillWeight = 120
$deviceTable.Columns['Type'].FillWeight = 160
$deviceTable.Columns['Type'].DefaultCellStyle.WrapMode = 'True'
$deviceTable.Columns['Status'].FillWeight = 105
foreach ($actionColumn in @(@('Config', 'Config', 'Config', 75), @('Open', 'Open', 'Open', 90), @('More', '', [string][char]0x22EE, 42))) {
    $column = New-Object System.Windows.Forms.DataGridViewButtonColumn
    $column.Name = $actionColumn[0]
    $column.HeaderText = $actionColumn[1]
    $column.Text = $actionColumn[2]
    $column.UseColumnTextForButtonValue = $true
    $column.AutoSizeMode = 'None'
    $column.Width = $actionColumn[3]
    $column.FlatStyle = 'Flat'
    $column.DefaultCellStyle.ForeColor = [System.Drawing.ColorTranslator]::FromHtml('#356DFF')
    $column.DefaultCellStyle.BackColor = $form.BackColor
    $null = $deviceTable.Columns.Add($column)
}
$deviceTable.Columns['Open'].DefaultCellStyle.BackColor = [System.Drawing.ColorTranslator]::FromHtml('#356DFF')
$deviceTable.Columns['Open'].DefaultCellStyle.ForeColor = [System.Drawing.Color]::White
$deviceTable.Add_CellPainting({
    param($sender, $event)
    if ($event.RowIndex -lt 0 -or $event.ColumnIndex -lt 0) { return }
    $column = $deviceTable.Columns[$event.ColumnIndex].Name
    if ($column -notin @('Open', 'Config', 'More')) { return }
    $selected = ($event.State -band [System.Windows.Forms.DataGridViewElementStates]::Selected) -ne 0
    $background = if ($selected) { $deviceTable.DefaultCellStyle.SelectionBackColor } else { $form.BackColor }
    $brush = New-Object System.Drawing.SolidBrush($background)
    $event.Graphics.FillRectangle($brush, $event.CellBounds)
    $brush.Dispose()
    $bounds = [System.Drawing.Rectangle]::new($event.CellBounds.X + 9, $event.CellBounds.Y + 15, $event.CellBounds.Width - 18, 28)
    $color = [System.Drawing.ColorTranslator]::FromHtml('#356DFF')
    if ($column -eq 'Open') {
        $brush = New-Object System.Drawing.SolidBrush($color)
        $event.Graphics.FillRectangle($brush, $bounds)
        $brush.Dispose()
        $color = [System.Drawing.Color]::White
    }
    $text = $deviceTable.Columns[$column].Text
    [System.Windows.Forms.TextRenderer]::DrawText($event.Graphics, $text, $form.Font, $bounds, $color, ([System.Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter))
    $event.Handled = $true
})
$deviceTable.Columns['Proxy'].ToolTipText = 'Saved SOCKS5 endpoint. Changes apply on the next Start.'
$deviceTable.Columns['Selected'].ToolTipText = 'Check devices for bulk actions. Click All to select or clear all.'
$script:selectionAnchor = $null
$deviceTable.Add_CellMouseClick({
    param($sender, $event)
    if ($event.Button -ne 'Left' -or $event.RowIndex -lt 0 -or $event.ColumnIndex -lt 0) { return }
    if ($script:job -and $script:job.Action -ne 'Status') { return }
    if ($deviceTable.Columns[$event.ColumnIndex].Name -notin @('Selected', 'Name')) { return }
    $row = $deviceTable.Rows[$event.RowIndex]
    if (([System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Shift) -and $null -ne $script:selectionAnchor) {
        $first = [Math]::Min($script:selectionAnchor, $event.RowIndex)
        $last = [Math]::Max($script:selectionAnchor, $event.RowIndex)
        for ($i = $first; $i -le $last; $i++) { $deviceTable.Rows[$i].Cells['Selected'].Value = $true }
    } else {
        $row.Cells['Selected'].Value = ($row.Cells['Selected'].Value -ne $true)
        $script:selectionAnchor = $event.RowIndex
    }
})
$deviceTable.Add_CellValueChanged({
    param($sender, $event)
    if ($event.RowIndex -lt 0 -or $event.ColumnIndex -ne 0) { return }
    $row = $deviceTable.Rows[$event.RowIndex]
    $name = [string]$row.Cells['Name'].Value
    if (-not $name) { return }
    if ($row.Cells['Selected'].Value -eq $true) { $script:checkedDevices[$name] = $true }
    else { $script:checkedDevices.Remove($name) }
    Update-SelectionCount
})
$deviceTable.Add_ColumnHeaderMouseClick({
    param($sender, $event)
    if ($event.ColumnIndex -eq 0 -and (-not $script:job -or $script:job.Action -eq 'Status')) {
        Set-AllDevicesChecked ($script:checkedDevices.Count -ne $deviceTable.Rows.Count)
    }
})
$deviceTable.Add_KeyDown({
    param($sender, $event)
    if ($event.Control -and $event.KeyCode -eq 'A') {
        Set-AllDevicesChecked $true
        $event.Handled = $true
        $event.SuppressKeyPress = $true
    } elseif ($event.KeyCode -eq 'Escape') {
        Set-AllDevicesChecked $false
        $event.Handled = $true
    } elseif ($event.KeyCode -eq 'Space' -and $deviceTable.SelectedRows.Count -gt 0) {
        $rows = @($deviceTable.SelectedRows)
        $check = @($rows | Where-Object { $_.Cells['Selected'].Value -ne $true }).Count -gt 0
        foreach ($row in $rows) { $row.Cells['Selected'].Value = $check }
        $event.Handled = $true
        $event.SuppressKeyPress = $true
    }
})
$form.Controls.Add($deviceTable)
$deviceMenu = New-Object System.Windows.Forms.ContextMenuStrip
$deviceMenu.Font = $form.Font
foreach ($entry in @(@('Apps / Install APK', 'Apps'), @('Open Chrome', 'Chrome'), @('Test proxy', 'TestProxy'), @('Close viewer', 'Close'), @('Shutdown device', 'Shutdown'), @('Delete machine', 'Delete'))) {
    $item = $deviceMenu.Items.Add($entry[0])
    $item.Tag = $entry[1]
    if ($entry[1] -eq 'Delete') { $item.ForeColor = [System.Drawing.Color]::Firebrick }
    $item.Add_Click({ Invoke-DeviceCommand $this.Tag })
}
function Invoke-DeviceCommand([string]$command) {
    if ($script:job) { return }
    try {
        $name = Get-SelectedDevice
        $null = Set-PhoneDevice $name
        switch ($command) {
            'Apps' {
                Start-Process powershell.exe -WindowStyle Hidden -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -File `"$PSScriptRoot\apps-panel.ps1`" -DeviceName $name"
            }
            'Config' { $null = Show-ProxySettings; Start-Action 'Status' }
            default { Start-Action $command }
        }
    } catch { $script:status.Text = $_.Exception.Message }
}
$deviceTable.Add_CellContentClick({
    param($sender, $event)
    if ($script:job -or $event.RowIndex -lt 0 -or $event.ColumnIndex -lt 0) { return }
    if ($deviceTable.Columns[$event.ColumnIndex].Name -notin @('Open', 'Config', 'More')) { return }
    $deviceTable.CurrentCell = $deviceTable.Rows[$event.RowIndex].Cells['Name']
    switch ($deviceTable.Columns[$event.ColumnIndex].Name) {
        'Open' { Invoke-DeviceCommand 'Start' }
        'Config' { Invoke-DeviceCommand 'Config' }
        'More' {
            $bounds = $deviceTable.GetCellDisplayRectangle($event.ColumnIndex, $event.RowIndex, $true)
            $deviceMenu.Show($deviceTable, [System.Drawing.Point]::new($bounds.Left, $bounds.Bottom))
        }
    }
})
$deviceTable.Add_CellMouseDown({
    param($sender, $event)
    if (-not $script:job -and $event.RowIndex -ge 0 -and $event.Button -eq 'Right') {
        $deviceTable.CurrentCell = $deviceTable.Rows[$event.RowIndex].Cells['Name']
        $deviceMenu.Show([System.Windows.Forms.Cursor]::Position)
    }
})
$deviceTable.Add_CellFormatting({
    param($sender, $event)
    if ($event.RowIndex -lt 0 -or $deviceTable.Columns[$event.ColumnIndex].Name -ne 'Status') { return }
    $color = switch -Regex ([string]$event.Value) {
        '^Running$' { '#219668'; break }
        'failed' { '#C44455'; break }
        '\.\.\.$|Restarting' { '#356DFF'; break }
        default { '#8491A5' }
    }
    $event.CellStyle.ForeColor = [System.Drawing.ColorTranslator]::FromHtml($color)
    $event.CellStyle.SelectionForeColor = $event.CellStyle.ForeColor
})
$countLabel = Add-Label '0 devices / 0 selected' 28 625 240 26
$countLabel.Anchor = 'Bottom, Left'
$footer = Add-Label 'Click checkbox or name to select. Shift+click: range  /  Ctrl+A: all  /  Esc: clear.' 280 625 850 26
$footer.Anchor = 'Bottom, Left'
$script:job = $null
$script:runDirectory = Join-Path $env:LOCALAPPDATA 'RedroidB12\logs'
$null = New-Item -ItemType Directory -Path $script:runDirectory -Force

function Get-SelectedDevice {
    if (-not $deviceTable.CurrentRow) { throw 'Select a device from the table first.' }
    return [string]$deviceTable.CurrentRow.Cells['Name'].Value
}
function Update-SelectionCount {
    if ($countLabel) { $countLabel.Text = "$($deviceTable.Rows.Count) devices / $($script:checkedDevices.Count) selected" }
}
function Set-AllDevicesChecked([bool]$Checked) {
    foreach ($row in $deviceTable.Rows) { $row.Cells['Selected'].Value = $Checked }
    Update-SelectionCount
}
function Start-BulkAction([string]$action) {
    if ($script:job -or $script:batch) { return }
    $names = @($deviceTable.Rows | Where-Object { $_.Cells['Selected'].Value -eq $true } | ForEach-Object { [string]$_.Cells['Name'].Value })
    if (-not $names.Count) { $script:status.Text = 'Check one or more devices first.'; return }
    try { foreach ($name in $names) { $null = Set-PhoneDevice $name } }
    catch { $script:status.Text = $_.Exception.Message; return }
    if ($action -eq 'Delete') {
        $answer = [System.Windows.Forms.MessageBox]::Show($form, "Delete these $($names.Count) devices and all their apps, accounts and saved Android data?`n`n$($names -join ', ')`n`nThis cannot be undone.", 'Delete selected devices', 'YesNo', 'Warning', 'Button2')
        if ($answer -ne 'Yes') { return }
    }
    $queue = New-Object 'System.Collections.Generic.Queue[string]'
    foreach ($name in $names) { $queue.Enqueue($name) }
    $script:batch = @{ Action = $action; Queue = $queue; Total = $names.Count; Failures = @(); Completed = 0 }
    Start-Action $action -TargetName $queue.Dequeue() -BatchItem
}
function Start-Action([string]$action, [string]$TargetName, [switch]$BatchItem) {
    if ($script:job -and ($script:job.Action -ne 'Status' -or $action -notin @('SelectAll','ClearSelection'))) { return }
    switch ($action) {
        'SelectAll' { Set-AllDevicesChecked $true; return }
        'ClearSelection' { Set-AllDevicesChecked $false; return }
        'BulkMenu' { $bulkMenu.Show($bulkButton, [System.Drawing.Point]::new(0, $bulkButton.Height)); return }
    }
    try {
        $name = 'redroid-b12'
        if ($action -eq 'Create') {
            $name = Show-ProxySettings -NewDevice
            if (-not $name) { return }
        } elseif ($action -ne 'Status') {
            $name = if ($TargetName) { $TargetName } else { Get-SelectedDevice }
            $null = Set-PhoneDevice $name
        }
        if ($action -eq 'Delete' -and -not $BatchItem) {
            $answer = [System.Windows.Forms.MessageBox]::Show($form, "Delete '$name' and all its installed apps, accounts and saved Android data? This cannot be undone.", 'Delete machine', 'YesNo', 'Warning', 'Button2')
            if ($answer -ne 'Yes') { return }
        }
    } catch { $script:status.Text = $_.Exception.Message; if ($BatchItem) { $script:batch = $null }; return }
    $script:status.Text = "$action in progress..."
    if ($BatchItem) { $script:status.Text = "$action : $name ($($script:batch.Completed + 1)/$($script:batch.Total))" }
    foreach ($button in $script:buttons) { $button.Enabled = ($action -eq 'Status' -and $button.Tag -in @('SelectAll','ClearSelection')) }
    $deviceTable.Enabled = ($action -eq 'Status')
    $rowStates = @{}
    $actionStatus = switch ($action) {
        'Start' { 'Starting...' }
        'Shutdown' { 'Shutting down...' }
        'Delete' { 'Deleting...' }
        'Close' { 'Closing viewer...' }
        'Chrome' { 'Opening Chrome...' }
        'TestProxy' { 'Testing proxy...' }
    }
    if ($actionStatus) {
        foreach ($row in $deviceTable.Rows) {
            if ($row.Cells['Name'].Value -eq $name) {
                $rowStates[$row.Index] = $row.Cells['Status'].Value
                $row.Cells['Status'].Value = $actionStatus
            }
        }
    }
    $id = [Guid]::NewGuid().ToString('N')
    $out = Join-Path $script:runDirectory "$id.out.log"
    $err = Join-Path $script:runDirectory "$id.err.log"
    $snapshotPath = Join-Path $script:runDirectory "$id.devices.json"
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\control-action.ps1`" -Action $action -Quality fast -DeviceName $name"
    if ($action -eq 'Status') { $arguments += " -StatusFile `"$snapshotPath`"" }
    try {
        $process = Start-Process powershell.exe -ArgumentList $arguments -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
        # Retain the native handle while the worker is alive. Windows PowerShell
        # can otherwise return a null ExitCode after the process has exited.
        $null = $process.Handle
        $script:job = @{ Process = $process; Out = $out; Err = $err; Action = $action; Logs = @{}; Snapshot = $snapshotPath; RowStates = $rowStates; DeviceName = $name; BatchItem = [bool]$BatchItem }
    } catch {
        $script:status.Text = 'Could not start action'
        $script:status.Text = $_.Exception.Message
        foreach ($button in $script:buttons) { $button.Enabled = $true }
        foreach ($index in $rowStates.Keys) { $deviceTable.Rows[$index].Cells['Status'].Value = $rowStates[$index] }
        $deviceTable.Enabled = $true
        if ($BatchItem) { $script:batch = $null; $script:status.Text = "Batch stopped: $($_.Exception.Message)" }
    }
}
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 500
$script:lastRefresh = Get-Date
$timer.Add_Tick({
    if (-not $script:job) {
        if (((Get-Date) - $script:lastRefresh).TotalSeconds -ge 10 -and -not $deviceMenu.Visible -and $form.Enabled -and [System.Windows.Forms.Form]::ActiveForm -eq $form) { Start-Action 'Status' }
        return
    }
    if ($script:job.Process.HasExited) {
        $script:job.Process.WaitForExit()
        $finishedAction = $script:job.Action
        $script:lastRefresh = Get-Date
        $succeeded = $script:job.Process.ExitCode -eq 0
        $batchItem = $script:job.BatchItem
        $finishedName = $script:job.DeviceName
        foreach ($index in $script:job.RowStates.Keys) {
            $deviceTable.Rows[$index].Cells['Status'].Value = if ($succeeded) { $script:job.RowStates[$index] } else { "$finishedAction failed" }
        }
        if ($script:job.Process.ExitCode -eq 0) {
            $script:status.Text = switch ($script:job.Action) {
                'Create' { 'Phone created / ready to start' }
                'Start' { 'Phone running - viewer opened' }
                'Close' { 'Viewer closed - Docker state unchanged' }
                'Shutdown' { 'Device stopped - data saved' }
                'Delete' { 'Machine and its saved data deleted' }
                'TestProxy' { 'Proxy connection successful' }
                'Chrome' { 'Chrome launch requested' }
                default { 'Status refreshed' }
            }
            if ($finishedAction -eq 'Status') {
                try {
                    $snapshot = Get-Content -Raw $script:job.Snapshot | ConvertFrom-Json
                    $selected = if ($deviceTable.CurrentRow) { $deviceTable.CurrentRow.Cells['Name'].Value } else { '' }
                    $checked = @($script:checkedDevices.Keys)
                    $script:selectionAnchor = $null
                    $deviceTable.Rows.Clear()
                    $script:checkedDevices.Clear()
                    foreach ($device in $snapshot.Devices) {
                        $index = $deviceTable.Rows.Add($false, [string]$device.Name, [string]$device.Proxy, [string]$device.Type, [string]$device.Status)
                        if ($device.Name -in $checked) { $deviceTable.Rows[$index].Cells['Selected'].Value = $true }
                        if ($device.Name -eq $selected) { $deviceTable.CurrentCell = $deviceTable.Rows[$index].Cells['Name'] }
                    }
                    $script:status.Text = $snapshot.Message
                    if ($script:batchSummary) { $script:status.Text = $script:batchSummary; $script:batchSummary = $null }
                    Update-SelectionCount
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
        $deviceTable.Enabled = $true
        if ($batchItem -and $script:batch) {
            $script:batch.Completed++
            if (-not $succeeded) { $script:batch.Failures += $finishedName }
            foreach ($row in $deviceTable.Rows) {
                if ($row.Cells['Name'].Value -eq $finishedName -and $succeeded) {
                    switch ($finishedAction) {
                        'Start' { $row.Cells['Status'].Value = 'Running' }
                        'Shutdown' { $row.Cells['Status'].Value = 'Stopped' }
                        'Delete' { $row.Cells['Status'].Value = 'Deleted'; $row.Cells['Selected'].Value = $false }
                    }
                }
            }
            if ($script:batch.Queue.Count) {
                Start-Action $script:batch.Action -TargetName $script:batch.Queue.Dequeue() -BatchItem
                return
            }
            $script:batchSummary = "$($script:batch.Action) finished: $($script:batch.Total - $script:batch.Failures.Count)/$($script:batch.Total) succeeded."
            if ($script:batch.Failures.Count) { $script:batchSummary += " Failed: $($script:batch.Failures -join ', ')." }
            $script:batch = $null
            Start-Action 'Status'
            return
        }
        if (($VerifyRefresh -or $VerifySelection) -and $finishedAction -eq 'Status') {
            if ($VerifySelection -and -not $script:selectionChecked) {
                Set-AllDevicesChecked $true
                if ($script:checkedDevices.Count -ne $deviceTable.Rows.Count) { throw 'Select all failed' }
                Set-AllDevicesChecked $false
                if ($script:checkedDevices.Count) { throw 'Clear selection failed' }
                $clickMethod = $deviceTable.GetType().GetMethod('OnCellMouseClick', [Reflection.BindingFlags]'Instance, NonPublic')
                $script:selectionNames = @()
                for ($i = 0; $i -lt [Math]::Min(2, $deviceTable.Rows.Count); $i++) {
                    # Exercise the same input handler as clicking the checkbox
                    # and the device name, including toggle-off/toggle-on.
                    $mouse = New-Object System.Windows.Forms.MouseEventArgs([System.Windows.Forms.MouseButtons]::Left, 1, 10, 10, 0)
                    $click = New-Object System.Windows.Forms.DataGridViewCellMouseEventArgs($i, $i, 10, 10, $mouse)
                    $name = [string]$deviceTable.Rows[$i].Cells['Name'].Value
                    $null = $clickMethod.Invoke($deviceTable, [object[]]@($click.PSObject.BaseObject))
                    if (-not $script:checkedDevices.ContainsKey($name)) { throw 'Click did not check the device' }
                    $null = $clickMethod.Invoke($deviceTable, [object[]]@($click.PSObject.BaseObject))
                    if ($script:checkedDevices.ContainsKey($name)) { throw 'Click did not uncheck the device' }
                    $null = $clickMethod.Invoke($deviceTable, [object[]]@($click.PSObject.BaseObject))
                    $script:selectionNames += $name
                }
                if ($script:checkedDevices.Count -ne $script:selectionNames.Count) { throw 'Multiple checkbox selection failed' }
                $script:selectionChecked = $true
                # Close-viewer only; this check never stops or deletes Android data.
                Start-BulkAction 'Close'
                return
            }
            if ($VerifySelection) {
                foreach ($name in $script:selectionNames) { if (-not $script:checkedDevices.ContainsKey($name)) { throw 'Selection lost during refresh' } }
                if ($script:status.Text -notlike 'Close finished: *succeeded.') { throw 'Bulk Close did not complete successfully' }
                Write-Host 'PASS: select all, clear, multiple checkboxes, sequential bulk Close and selection preserved after refresh.'
            }
            if ($PreviewPath) {
                $bitmap = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
                $form.DrawToBitmap($bitmap, $form.ClientRectangle)
                $bitmap.Save($PreviewPath)
                $bitmap.Dispose()
            }
            Write-Host "Refresh result: $($script:status.Text)"
            Write-Host "Device rows: $($deviceTable.Rows.Count)"
            foreach ($row in $deviceTable.Rows) { Write-Host "Device: $($row.Cells['Name'].Value) / $($row.Cells['Status'].Value)" }
            $script:refreshPassed = $succeeded -and $deviceTable.Rows.Count -gt 0
            $form.Close()
        }
        if ($succeeded -and $finishedAction -in @('Create', 'Start', 'Shutdown', 'Delete')) { Start-Action 'Status' }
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
finally { $timer.Stop(); $timer.Dispose(); $deviceMenu.Dispose(); $bulkMenu.Dispose(); $form.Dispose() }
if (($VerifyRefresh -or $VerifySelection) -and -not $script:refreshPassed) { exit 1 }
