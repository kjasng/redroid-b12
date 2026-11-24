$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\log-reader.ps1"
$path = Join-Path $env:TEMP ([Guid]::NewGuid().ToString('N') + '.log')
$writer = $null
try {
    if ((Read-SharedLog $path 'cached') -ne 'cached') { throw 'Missing-file fallback failed' }
    $writer = [IO.File]::Open($path, 'Create', 'Write', 'Read')
    $bytes = [Text.Encoding]::UTF8.GetBytes('worker output')
    $writer.Write($bytes, 0, $bytes.Length)
    $writer.Flush()
    if ((Read-SharedLog $path) -ne 'worker output') { throw 'Concurrent writer read failed' }
    $writer.Dispose()
    $writer = [IO.File]::Open($path, 'Open', 'Write', 'None')
    if ((Read-SharedLog $path 'cached') -ne 'cached') { throw 'Exclusive-lock fallback failed' }
    $writer.Dispose()
    $writer = $null
    if ((Read-SharedLog $path) -ne 'worker output') { throw 'Recovery after unlock failed' }
    Write-Output 'PASS: concurrent writer, exclusive lock, missing file, and recovery.'
} finally {
    if ($writer) { $writer.Dispose() }
    Remove-Item $path -ErrorAction SilentlyContinue
}
