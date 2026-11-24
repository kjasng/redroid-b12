function Read-SharedLog {
    param([string]$Path, [string]$Previous = '')
    $stream = $null
    $reader = $null
    try {
        $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read,
            ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        $reader = New-Object IO.StreamReader($stream)
        return $reader.ReadToEnd()
    } catch [IO.IOException] {
        # Missing, rotating or exclusively locked logs are retried on the next tick.
        return $Previous
    } catch [UnauthorizedAccessException] {
        return $Previous
    } finally {
        if ($reader) { $reader.Dispose() }
        elseif ($stream) { $stream.Dispose() }
    }
}
