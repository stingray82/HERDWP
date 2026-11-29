# Shared configuration and project path resolution.
function SettingPath([string]$Value, [string]$Base) {
    $v = [Environment]::ExpandEnvironmentVariables($Value)
    if (![IO.Path]::IsPathRooted($v)) { $v = Join-Path $Base $v }
    return [IO.Path]::GetFullPath($v)
}

# Reject duplicate keys before Windows PowerShell silently collapses them.
function AssertUniqueConfigKeys([string]$json) {
    $tokens=[regex]::Matches($json,'"(?:\\.|[^"\\])*"|[{}\[\]:,]')
    $stack=New-Object System.Collections.Stack
    for ($i=0;$i -lt $tokens.Count;$i++) {
        $t=$tokens[$i].Value
        if ($t -eq '{' -or $t -eq '[') { $stack.Push(@{kind=$t;keys=@{}}); continue }
        if ($t -eq '}' -or $t -eq ']') { if ($stack.Count) { $null=$stack.Pop() }; continue }
        if ($t.StartsWith('"') -and $i+1 -lt $tokens.Count -and $tokens[$i+1].Value -eq ':' -and $stack.Count -and $stack.Peek()['kind'] -eq '{') {
            $key=(('{"key":'+$t+'}') | ConvertFrom-Json).key
            $keys=$stack.Peek()['keys']
            if ($keys.ContainsKey($key)) { throw 'Duplicate JSON configuration property detected (case-insensitive). Remove duplicate keys before continuing.' }
            $keys[$key]=$true
        }
    }
}
function ReadPrivateConfig([string]$path) {
    $json=[IO.File]::ReadAllText($path)
    AssertUniqueConfigKeys $json
    $value=$json | ConvertFrom-Json
    if ($value -isnot [pscustomobject]) { throw 'Config must be a JSON object.' }
    return $value
}
