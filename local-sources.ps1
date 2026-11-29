# Read-only local mirrors. URL credentials are never used as filesystem paths.
function TestPathOverlap($a,$b) {
    $a=[IO.Path]::GetFullPath($a).TrimEnd('\','/'); $b=[IO.Path]::GetFullPath($b).TrimEnd('\','/'); $s=[IO.Path]::DirectorySeparatorChar
    return ($a -eq $b -or $a.StartsWith($b+$s,[StringComparison]::OrdinalIgnoreCase) -or $b.StartsWith($a+$s,[StringComparison]::OrdinalIgnoreCase))
}
function AssertLocalPath($path) {
    $q=$path
    while ($q) {
        if (Test-Path -LiteralPath $q) { if ((Get-Item -LiteralPath $q -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked local package paths are refused.' } }
        $parent=Split-Path -Parent $q; if ($parent -eq $q) { break }; $q=$parent
    }
}
function LocalSourceMappings {
    if (!$c.localPackageSources.enabled) { return }
    foreach ($m in @($c.localPackageSources.mappings)) {
        $prefix=$null
        if (![Uri]::TryCreate([string]$m.urlPrefix,[UriKind]::Absolute,[ref]$prefix) -or $prefix.Scheme -ne 'https' -or $prefix.UserInfo -or $prefix.Query -or $prefix.Fragment) { throw 'Local package mapping requires an HTTPS prefix without credentials, query or fragment.' }
        if (!$m.fileQueryParameter -and !$prefix.AbsolutePath.EndsWith('/')) { throw 'Local package directory URL prefix must end in /.' }
        if (!$m.localDirectory) { throw 'Local package mapping requires localDirectory.' }
        $dir=SettingPath $m.localDirectory $base
        AssertLocalPath $dir
        [pscustomobject]@{Uri=$prefix;Directory=$dir;FileQueryParameter=[string]$m.fileQueryParameter}
    }
}
function AssertLocalStorageSeparation {
    foreach ($m in @(LocalSourceMappings)) {
        foreach ($folder in @($cacheRoot,$script:packageRoot,$script:packageVault,$script:backupRoot,(SettingPath $c.herdRoot $base))) {
            if ($folder -and (TestPathOverlap $folder $m.Directory)) { throw 'Local package repository must not overlap managed storage or Herd sites.' }
        }
    }
}
function ResolveLocalZip([string]$url) {
    $u=$null
    if (![Uri]::TryCreate($url,[UriKind]::Absolute,[ref]$u)) { return }
    $matchesLocal=@(LocalSourceMappings | Where-Object { $u.Scheme -eq $_.Uri.Scheme -and $u.IdnHost -eq $_.Uri.IdnHost -and $u.Port -eq $_.Uri.Port -and $(if ($_.FileQueryParameter) { $u.AbsolutePath -ceq $_.Uri.AbsolutePath } else { $u.AbsolutePath.StartsWith($_.Uri.AbsolutePath,[StringComparison]::Ordinal) }) } | Sort-Object { $_.Uri.AbsolutePath.Length } -Descending)
    if (!$matchesLocal.Count) { return }
    $m=$matchesLocal[0]; $rel=''
    if ($m.FileQueryParameter) {
        $values=@(foreach ($pair in $u.Query.TrimStart('?').Split('&')) { $kv=$pair.Split('=',2); if ($kv.Count -eq 2 -and [Uri]::UnescapeDataString($kv[0]) -ceq $m.FileQueryParameter) { [Uri]::UnescapeDataString($kv[1].Replace('+',' ')) } })
        if ($values.Count -ne 1) { throw 'Local package URL requires exactly one filename query parameter.' }; $rel=$values[0]
    } else { $rel=[Uri]::UnescapeDataString($u.AbsolutePath.Substring($m.Uri.AbsolutePath.Length)) }
    # Reject traversal, Windows devices, alternate data streams and ambiguous encoded separators.
    if (!$rel -or $rel -match '[\\:%\x00-\x1f<>"|?*]' -or $rel -notmatch '\.zip$') { throw 'Unsafe or invalid local ZIP path.' }
    foreach ($part in $rel.Split('/')) { if (!$part -or $part -in @('.','..') -or $part -match '[. ]$' -or $part -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)') { throw 'Unsafe local ZIP path component.' } }
    $path=SettingPath ($rel.Replace('/',[IO.Path]::DirectorySeparatorChar)) $m.Directory
    if (!$path.StartsWith($m.Directory.TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Local package path escapes repository.' }
    AssertLocalPath $path
    if (Test-Path -LiteralPath $path -PathType Leaf) { return $path }
    if ($c.localPackageSources.fallbackToRemote -ne $true) { throw 'Mapped local ZIP missing; remote fallback disabled.' }
}
