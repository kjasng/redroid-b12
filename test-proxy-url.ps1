$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\proxy-settings.ps1"
$proxy = ConvertFrom-PhoneProxyUrl 'socks5h://example.user:p%40ss%3Aword@127.0.0.1:9093'
if ($proxy.server -ne '127.0.0.1' -or $proxy.server_port -ne 9093 -or $proxy.username -ne 'example.user' -or $proxy.password -ne 'p@ss:word') { throw 'Authenticated URL parsing failed' }
$roundtrip = ConvertFrom-PhoneProxyUrl (ConvertTo-PhoneProxyUrl $proxy)
if ($roundtrip.password -ne $proxy.password) { throw 'Credential roundtrip failed' }
$proxy = ConvertFrom-PhoneProxyUrl 'socks5h://proxy.example.com:1080'
if ($proxy.username -or $proxy.password -or $proxy.server -ne 'proxy.example.com') { throw 'Unauthenticated URL parsing failed' }
foreach ($invalid in @('', 'host:1080', 'http://host:1080', 'socks5h://host', 'socks5h://host:0', 'socks5h://host:70000', 'socks5h://host:1080/path', 'socks5h://host:1080?query=1', 'socks5h://user@host:1080', 'socks5h://user:%zz@host:1080')) {
    $rejected = $false
    try { $null = ConvertFrom-PhoneProxyUrl $invalid } catch { $rejected = $true }
    if (-not $rejected) { throw 'Invalid URL was accepted' }
}
Write-Output 'PASS: proxy URL parsing, credential escaping, roundtrip and invalid input rejection.'
