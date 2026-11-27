function ConvertFrom-PhoneProxyUrl([string]$Text) {
    $uri = $null
    $value = $Text.Trim()
    if ($value -match '\s|%(?![0-9a-fA-F]{2})' -or
        -not [uri]::TryCreate($value, [UriKind]::Absolute, [ref]$uri) -or
        $uri.Scheme -ne 'socks5h' -or
        $uri.HostNameType -notin @('IPv4', 'Dns') -or
        $uri.Port -lt 1 -or $uri.Port -gt 65535 -or
        $uri.Query -or $uri.Fragment -or $uri.AbsolutePath -notin @('', '/')) {
        throw 'Enter a proxy URL: socks5h://username:password@host:port or socks5h://host:port. Encode special characters in credentials (for example @ as %40).'
    }
    $username = ''
    $password = ''
    if ($uri.UserInfo) {
        $parts = $uri.UserInfo -split ':', 2
        if ($parts.Count -ne 2 -or -not $parts[0]) { throw 'Proxy credentials must use username:password before @.' }
        $username = [uri]::UnescapeDataString($parts[0])
        $password = [uri]::UnescapeDataString($parts[1])
    }
    return [pscustomobject]@{ server = $uri.Host; server_port = $uri.Port; username = $username; password = $password }
}
function ConvertTo-PhoneProxyUrl($Proxy) {
    $auth = ''
    if ($Proxy.username) { $auth = "$([uri]::EscapeDataString($Proxy.username)):$([uri]::EscapeDataString($Proxy.password))@" }
    return "socks5h://${auth}$($Proxy.server):$($Proxy.server_port)"
}
function Get-PhoneProxy {
    $path = if ($env:PHONE_PROXY_PATH) { $env:PHONE_PROXY_PATH } else { Join-Path $PSScriptRoot 'proxy/config.json' }
    if (-not (Test-Path $path)) { throw 'Proxy required. Open Proxy settings and save a SOCKS5 server.' }
    $config = Get-Content -Raw $path | ConvertFrom-Json
    $upstream = @($config.outbounds | Where-Object tag -eq 'upstream')
    if ($upstream.Count -ne 1 -or $upstream[0].type -ne 'socks' -or [uri]::CheckHostName($upstream[0].server) -notin @('IPv4','Dns') -or $upstream[0].server_port -lt 1 -or $upstream[0].server_port -gt 65535) {
        throw 'A valid SOCKS5 proxy host and port are required.'
    }
    return $upstream[0]
}
function Test-PhoneProxy {
    $proxy = Get-PhoneProxy
    $hostName = $proxy.server
    if ($hostName.Contains(':')) { $hostName = "[$hostName]" }
    $uri = "socks5h://${hostName}:$($proxy.server_port)"
    if ($proxy.username) {
        $uri = "socks5h://$([uri]::EscapeDataString($proxy.username)):$([uri]::EscapeDataString($proxy.password))@${hostName}:$($proxy.server_port)"
    }
    # Credentials travel on stdin, not in the process command line or GUI logs.
    $result = ('proxy = "' + $uri + '"') | & curl.exe --config - --silent --fail --connect-timeout 12 --max-time 25 https://api.ipify.org
    if ($LASTEXITCODE -ne 0 -or -not $result) { throw 'Proxy test failed. Check server, port, credentials and connectivity.' }
    Write-Host "Proxy connected. Public IP: $result"
}
function Show-ProxySettings {
    param([switch]$NewDevice)
    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = 'Required SOCKS5 proxy'
    $dialog.Size = New-Object System.Drawing.Size(650, 230)
    $dialog.StartPosition = 'CenterParent'
    $dialog.FormBorderStyle = 'FixedDialog'
    $dialog.MaximizeBox = $false
    $fields = @{}
    $names = @('Proxy')
    if ($NewDevice) {
        $dialog.Text = 'Create Android device'
        $dialog.Height += 45
        $names = @('Name') + $names
    }
    for ($i = 0; $i -lt $names.Count; $i++) {
        $label = New-Object System.Windows.Forms.Label
        $label.Text = $names[$i]
        $label.SetBounds(20, (25 + $i * 45), 95, 25)
        $dialog.Controls.Add($label)
        $box = New-Object System.Windows.Forms.TextBox
        $box.SetBounds(120, (22 + $i * 45), 500, 28)
        $dialog.Controls.Add($box)
        $fields[$names[$i]] = $box
    }
    $fields.Proxy.UseSystemPasswordChar = $true
    $showProxy = New-Object System.Windows.Forms.CheckBox
    $showProxy.Text = 'Show proxy URL'
    $showProxy.SetBounds(120, (57 + ($names.Count - 1) * 45), 240, 25)
    $showProxy.Add_CheckedChanged({ $fields.Proxy.UseSystemPasswordChar = -not $showProxy.Checked })
    $dialog.Controls.Add($showProxy)
    try {
        if ($NewDevice) { throw 'New device requires its own proxy' }
        $p = Get-PhoneProxy
        $fields.Proxy.Text = ConvertTo-PhoneProxyUrl $p
    } catch { $fields.Proxy.Text = '' }
    $note = New-Object System.Windows.Forms.Label
    $note.Text = 'Proxy: socks5h://username:password@host:port (or socks5h://host:port). Save applies on the next Start.'
    $note.SetBounds(20, 92, 600, 45)
    if ($NewDevice) { $note.Top += 45; $note.Text = 'Name and Proxy are required. Format: socks5h://username:password@host:port (or socks5h://host:port).' }
    $dialog.Controls.Add($note)
    $save = New-Object System.Windows.Forms.Button
    $save.Text = 'Save'
    $save.SetBounds(510, 145, 110, 32)
    if ($NewDevice) { $save.Top += 45; $save.Text = 'Create' }
    $dialog.Controls.Add($save)
    if ($NewDevice) {
        $dialog.Height += 45
        $note.Top += 45
        $save.Top += 45
        $profileLabel = New-Object System.Windows.Forms.Label
        $profileLabel.Text = 'Profile'
        $profileLabel.SetBounds(20, 140, 95, 25)
        $dialog.Controls.Add($profileLabel)
        $profileBox = New-Object System.Windows.Forms.ComboBox
        $profileBox.DropDownStyle = 'DropDownList'
        $profileBox.SetBounds(120, 137, 500, 28)
        $profileKeys = @((Get-PhoneProfiles).PSObject.Properties.Name)
        foreach ($key in $profileKeys) { $null = $profileBox.Items.Add((Get-PhoneProfiles).PSObject.Properties[$key].Value.Label) }
        $profileBox.SelectedIndex = 0
        $dialog.Controls.Add($profileBox)
    }
    $save.Add_Click({
        try {
            $parsed = ConvertFrom-PhoneProxyUrl $fields.Proxy.Text
            $path = if ($env:PHONE_PROXY_PATH) { $env:PHONE_PROXY_PATH } else { Join-Path $PSScriptRoot 'proxy/config.json' }
            $source = if (-not $NewDevice -and (Test-Path $path)) { $path } else { Join-Path $PSScriptRoot 'proxy/config.template.json' }
            $config = Get-Content -Raw $source | ConvertFrom-Json
            $p = $config.outbounds | Where-Object tag -eq 'upstream'
            $p.server = $parsed.server
            $p.server_port = $parsed.server_port
            $p.username = $parsed.username
            $p.password = $parsed.password
            $json = $config | ConvertTo-Json -Depth 30
            if ($NewDevice) {
                $dialog.Tag = (New-PhoneDevice -Name $fields.Name.Text.Trim() -Config $config -Profile $profileKeys[$profileBox.SelectedIndex]).Name
            } else {
                [IO.File]::WriteAllText($path, $json, (New-Object Text.UTF8Encoding($false)))
            }
            $dialog.DialogResult = 'OK'
            $dialog.Close()
        } catch { $null = [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Proxy settings') }
    })
    $null = $dialog.ShowDialog($form)
    $result = $dialog.Tag
    $dialog.Dispose()
    return $result
}
