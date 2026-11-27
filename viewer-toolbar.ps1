param([Parameter(Mandatory)][string]$DeviceName, [int]$ViewerProcessId, [switch]$SmokeTest)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms,System.Drawing -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class PhoneWindow {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll", EntryPoint="SetWindowLongPtrW")] public static extern IntPtr SetWindowLongPtr(IntPtr h, int index, IntPtr value);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int width, int height, uint flags);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int attribute, out RECT r, int size);
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
}
public class DeviceToolsForm : System.Windows.Forms.Form {
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override System.Windows.Forms.CreateParams CreateParams {
        get {
            var p = base.CreateParams;
            p.ExStyle |= 0x08000000; // WS_EX_NOACTIVATE: keep input focus on scrcpy
            return p;
        }
    }
}
'@
# DWM bounds are physical pixels. Use the same coordinate space for the toolbar
# on scaled displays instead of mixing physical and DPI-virtualized positions.
$null = [PhoneWindow]::SetThreadDpiAwarenessContext([IntPtr]::new(-4))
[Windows.Forms.Application]::EnableVisualStyles()
$form = New-Object DeviceToolsForm
$form.Text = "$DeviceName - Tools"
$form.ClientSize = New-Object Drawing.Size(174, 310)
$form.FormBorderStyle = 'None'
$form.StartPosition = 'Manual'
$form.ShowInTaskbar = $false
$form.BackColor = [Drawing.ColorTranslator]::FromHtml('#F7F9FD')
$form.Font = New-Object Drawing.Font('Segoe UI', 9)
$title = New-Object Windows.Forms.Label
$title.Text = $DeviceName
$title.SetBounds(12, 10, 150, 25)
$form.Controls.Add($title)
$script:shutdown = $null
$script:buttons = @()
function Open-DeviceApps([string]$InitialAction) {
    Start-Process powershell.exe -WindowStyle Hidden -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -File `"$PSScriptRoot\apps-panel.ps1`" -DeviceName $DeviceName -InitialAction $InitialAction"
}
foreach ($entry in @(@('Install APK...', 'InstallApk'), @('Apps / Installed', 'List'), @('Install Gmail', 'Gmail'), @('Install Chrome', 'Chrome'), @('Shutdown device', 'Shutdown'))) {
    $button = New-Object Windows.Forms.Button
    $button.Text = $entry[0]
    $button.Tag = $entry[1]
    $button.SetBounds(12, (40 + $script:buttons.Count * 40), 150, 34)
    $button.FlatStyle = 'Flat'
    $button.BackColor = [Drawing.Color]::White
    $button.ForeColor = [Drawing.ColorTranslator]::FromHtml('#356DFF')
    $button.FlatAppearance.BorderColor = [Drawing.ColorTranslator]::FromHtml('#DCE4F2')
    $button.Add_Click({
        try {
            if ($this.Tag -eq 'Shutdown') {
                $directory = Join-Path $env:LOCALAPPDATA 'RedroidB12\logs'
                $null = New-Item -ItemType Directory -Force $directory
                $script:log = Join-Path $directory ([Guid]::NewGuid().ToString('N'))
                $script:shutdown = Start-Process powershell.exe -WindowStyle Hidden -PassThru -RedirectStandardOutput "$script:log.out" -RedirectStandardError "$script:log.err" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\control-action.ps1`" -Action Shutdown -DeviceName $DeviceName"
                $null = $script:shutdown.Handle
                foreach ($b in $script:buttons) { $b.Enabled = $false }
                $status.Text = 'Shutting down...'
            } else { Open-DeviceApps $this.Tag }
        } catch { $status.Text = $_.Exception.Message }
    })
    $form.Controls.Add($button)
    $script:buttons += $button
}
$status = New-Object Windows.Forms.Label
$status.Text = 'Tools for this device'
$status.SetBounds(12, 245, 150, 60)
$form.Controls.Add($status)
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 30
$script:owned = $false
$script:deadline = (Get-Date).AddSeconds(20)
$timer.Add_Tick({
    if ($script:shutdown) {
        if ($script:shutdown.HasExited) {
            $script:shutdown.WaitForExit()
            if ($script:shutdown.ExitCode -ne 0) {
                $message = Get-Content "$script:log.out" -Raw -ErrorAction SilentlyContinue
                [Windows.Forms.MessageBox]::Show($message, 'Device shutdown failed') | Out-Null
            }
            $script:shutdown.Dispose()
            $script:shutdown = $null
            $form.Close()
        }
        return
    }
    $viewer = Get-Process -Id $ViewerProcessId -ErrorAction SilentlyContinue
    if (-not $viewer) { $form.Close(); return }
    $handle = $viewer.MainWindowHandle
    if ($handle -eq [IntPtr]::Zero) {
        if ((Get-Date) -gt $script:deadline) { $form.Close() }
        return
    }
    if ([PhoneWindow]::IsIconic($handle)) { $form.Hide(); return }
    if (-not $script:owned) {
        # Make the toolbar an owned window of scrcpy: shared minimize/z-order,
        # without embedding or interfering with the Android video surface.
        $null = [PhoneWindow]::SetWindowLongPtr($form.Handle, -8, $handle)
        $script:owned = $true
    }
    if (-not $form.Visible) { $form.Show() }
    $rect = New-Object PhoneWindow+RECT
    if ([PhoneWindow]::GetWindowRect($handle, [ref]$rect)) {
        $area = [Windows.Forms.Screen]::FromHandle($handle).WorkingArea
        # Reserve space on the right rather than flipping tools to the left.
        if ($rect.Right + $form.Width -gt $area.Right -and ($rect.Right - $rect.Left + $form.Width) -le $area.Width) {
            $shift = $rect.Right + $form.Width - $area.Right
            $null = [PhoneWindow]::SetWindowPos($handle, [IntPtr]::Zero, ($rect.Left - $shift), $rect.Top, 0, 0, 0x15)
            $rect.Right -= $shift
        }
        $visible = New-Object PhoneWindow+RECT
        if ([PhoneWindow]::DwmGetWindowAttribute($handle, 9, [ref]$visible, 16) -eq 0) { $rect = $visible }
        # Cover the outermost border pixel so there is no seam or shadow gap.
        $x = $rect.Right - 1
        $y = $rect.Top
        $null = [PhoneWindow]::SetWindowPos($form.Handle, [IntPtr]::Zero, $x, $y, $form.Width, ($rect.Bottom - $rect.Top), 0x14)
    }
    # Ownership keeps tools above their phone without repeatedly changing
    # foreground/topmost state, which can interfere with scrcpy input focus.
})
$form.Add_FormClosing({ if ($script:shutdown) { $_.Cancel = $true } })
if ($SmokeTest) { Write-Output 'Viewer toolbar constructed: five device-scoped actions.'; $form.Dispose(); $timer.Dispose(); exit 0 }
$timer.Start()
try { [Windows.Forms.Application]::Run($form) }
finally { $timer.Dispose(); $form.Dispose() }
