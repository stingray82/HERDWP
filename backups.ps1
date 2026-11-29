# Backup catalogue and removal. Never infer database ownership from a folder name alone.
function TestSiteLabel([string]$name) { return ($name -cmatch '^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$') }
function AssertBackupRoot {
    $br=[IO.Path]::GetFullPath($script:backupRoot).TrimEnd('\','/')
    $hr=[IO.Path]::GetFullPath($root).TrimEnd('\','/')
    $sep=[IO.Path]::DirectorySeparatorChar
    if ($br -eq $hr -or $br.StartsWith($hr+$sep,[StringComparison]::OrdinalIgnoreCase) -or $hr.StartsWith($br+$sep,[StringComparison]::OrdinalIgnoreCase)) { throw 'Backup and Herd directories must be separate, non-overlapping paths.' }
    foreach ($path in @($br,$hr)) {
        $p=$path
        while ($p) {
            if (Test-Path -LiteralPath $p) {
                $item=Get-Item -LiteralPath $p -Force
                if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unsafe directory: $p" }
            }
            $parent=Split-Path -Parent $p
            if ($parent -eq $p) { break }; $p=$parent
        }
    }
}
function TestBackupActive($folder) {
    $p=Join-Path $folder 'backup.lock'
    if (!(Test-Path -LiteralPath $p)) { return $false }
    try { $handle=[IO.File]::Open($p,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None); $handle.Dispose(); return $false }
    catch { return $true }
}
function ReadBackupMetadata($path) {
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return }
    $raw=Get-Content -LiteralPath $path -Raw
    AssertUniqueConfigKeys $raw
    return ($raw | ConvertFrom-Json)
}
function GetBackupOwnership($m) {
    # Ownership comes exclusively from committed or pending metadata, never site files.
    $endpoint=[string]$m.databaseHost; $sourceRoot=[string]$m.herdRoot
    if ($endpoint -notmatch '^127\.0\.0\.1:([1-9]\d{0,4})$' -or !$sourceRoot -or $sourceRoot -notmatch '^[A-Za-z]:[\\/]') { return @{Owner='Unknown';Endpoint='unknown'} }
    if ([int]($endpoint.Split(':')[1]) -gt 65535) { return @{Owner='Unknown';Endpoint='unknown'} }
    $expected="127.0.0.1:$([int]$c.database.port)"
    if ($c.database.host -ne '127.0.0.1' -or $endpoint -cne $expected -or $sourceRoot.TrimEnd('\','/') -ne $root.TrimEnd('\','/')) { return @{Owner='Other';Endpoint=$endpoint} }
    return @{Owner='Current';Endpoint=$endpoint}
}
function ReadBackupEntry($folder,[switch]$IncludeIncomplete) {
    if (!$folder.PSIsContainer -or $folder.Name -cnotmatch '^([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)-(\d{8}-\d{6})-[a-f0-9]{6}$') { throw 'Not a HerdWP backup directory.' }
    $name=$Matches[1]; $date=$Matches[2]
    $tree=@(GetSafeTree $folder.FullName)
    if (TestBackupActive $folder.FullName) { throw 'Backup is currently in progress or locked.' }
    $manifest=Join-Path $folder.FullName 'manifest.json'; $pending=Join-Path $folder.FullName 'backup.pending.json'
    $sql=Join-Path $folder.FullName 'database.sql'; $wp=Join-Path $folder.FullName 'files/wp-config.php'
    $m=$null; $problem=''; $valid=$false
    if (!(Test-Path -LiteralPath $manifest -PathType Leaf)) { $problem='Missing completion manifest.' }
    else {
        # Invalid manifests are not treated as disposable incomplete backups.
        $m=ReadBackupMetadata $manifest
        if ($m.format -ne 1 -or $m.site -cne $name -or $m.db -cne ('wp_'+$name.Replace('-','_')) -or $m.url -notmatch '^https?://[a-z0-9-]+\.[a-z0-9.-]+$') { throw 'Invalid backup manifest.' }
        if (!(Test-Path -LiteralPath $sql -PathType Leaf) -or (Get-Item -LiteralPath $sql).Length -eq 0) { $problem='Missing or empty SQL dump.' }
        else {
            $hasFiles=Test-Path -LiteralPath $wp -PathType Leaf
            if (!$hasFiles) { try { $hasFiles=TestCompressedFiles $folder.FullName } catch { $hasFiles=$false } }
            if ($hasFiles) { $valid=$true } else { $problem='Missing or invalid backup files.' }
        }
    }
    if (!$valid) {
        if (!$IncludeIncomplete) { throw 'Incomplete backup.' }
        if (!$m -and (Test-Path -LiteralPath $pending -PathType Leaf)) {
            $m=ReadBackupMetadata $pending
            if ($m.format -ne 1 -or $m.site -cne $name -or $m.db -cne ('wp_'+$name.Replace('-','_'))) { throw 'Invalid pending backup metadata.' }
        }
        if (!(Test-Path -LiteralPath (Join-Path $folder.FullName 'files') -PathType Container) -and !(Test-Path -LiteralPath $sql -PathType Leaf) -and !(Test-Path -LiteralPath $pending -PathType Leaf) -and !(Test-Path -LiteralPath (Join-Path $folder.FullName 'files.zip') -PathType Leaf)) { throw 'No recognizable backup artifacts.' }
    }
    $ownership=GetBackupOwnership $m
    $status=if (!$valid) {'Incomplete'} elseif ($ownership.Owner -eq 'Other') {'Other configuration'} elseif ($ownership.Owner -eq 'Unknown') {'Unknown owner'} elseif (Test-Path -LiteralPath (Join-Path $root $name)) {'Present'} else {'Orphaned'}
    $size=($tree | Where-Object { !$_.IsDirectory } | Measure-Object Length -Sum).Sum
    [pscustomobject]@{Id=$folder.Name;Site=$name;Date=$date;Bytes=[long]$size;Status=$status;Path=$folder.FullName;Owner=$ownership.Owner;Endpoint=$ownership.Endpoint;Complete=$valid;Problem=$problem}
}
function GetBackupEntries([switch]$IncludeIncomplete) {
    AssertBackupRoot
    if (!(Test-Path -LiteralPath $script:backupRoot -PathType Container)) { return }
    foreach ($folder in Get-ChildItem -LiteralPath $script:backupRoot -Directory -Force) {
        if ($folder.Name -like '.restore-*') { continue }
        try { ReadBackupEntry $folder -IncludeIncomplete:$IncludeIncomplete } catch { ShowWarning "Skipping $($folder.Name): $($_.Exception.Message)" }
    }
}
function ShowBackupEntries($entries) {
    $entries=@($entries)
    if (!$entries.Count) { ShowText 'No matching backups.'; return }
    for ($i=0;$i -lt $entries.Count;$i++) {
        $e=$entries[$i]
        ShowText ('{0,3}. {1} | {2} | {3:N2} MiB | {4}' -f ($i+1),$e.Id,$e.Status,($e.Bytes/1MB),$e.Endpoint)
    }
    $bytes=($entries | Measure-Object Bytes -Sum).Sum
    ShowText ('Total: {0} backups, {1:N2} MiB' -f $entries.Count,($bytes/1MB))
}
function SelectBackupEntries($entries,[switch]$Single) {
    ShowBackupEntries $entries
    if (!$entries.Count) { return }
    $answer=Read-Host 'Select numbers or ranges (e.g. 1,3,5-8), all; Enter cancels'
    if (!$answer) { return }
    $indices=@(SelectNumberedItems @(1..$entries.Count) $answer)
    if ($Single -and $indices.Count -ne 1) { throw 'Select exactly one backup.' }
    foreach ($index in $indices) { $entries[$index-1] }
}
function RemoveBackupEntries($entries,[switch]$OnlyOrphaned,[switch]$OnlyIncomplete,[switch]$OnlyUnknown) {
    AssertBackupRoot
    foreach ($entry in @($entries)) {
        $p=Join-Path $script:backupRoot $entry.Id
        $fresh=ReadBackupEntry (Get-Item -LiteralPath $p -Force) -IncludeIncomplete:($OnlyIncomplete -or $OnlyUnknown)
        if ($fresh.Site -cne $entry.Site -or $fresh.Path -ne $entry.Path -or $fresh.Owner -ne $entry.Owner -or $fresh.Endpoint -ne $entry.Endpoint) { throw 'Backup changed; refusing deletion.' }
        if ($OnlyUnknown) { if ($fresh.Owner -ne 'Unknown') { throw 'Backup ownership changed; refusing deletion.' } }
        elseif ($OnlyIncomplete) { if ($fresh.Complete -or $fresh.Owner -eq 'Other') { throw 'Not an eligible incomplete backup.' } }
        else { if (!$fresh.Complete -or $fresh.Owner -ne 'Current') { throw 'Backup ownership not validated for this configuration.' } }
        if ($OnlyOrphaned -and $fresh.Status -ne 'Orphaned') { throw 'Site folder now exists or ownership changed; refusing orphan prune.' }
        RemoveSafeTree $fresh.Path
        ShowText "Removed backup: $($fresh.Id)"
    }
}
function BackupAction {
    $entries=@(GetBackupEntries -IncludeIncomplete | Sort-Object Date,Id -Descending)
    if ($Site) {
        if (!(TestSiteLabel $Site)) { throw 'Invalid site name.' }
        $entries=@($entries | Where-Object Site -CEQ $Site)
    }
    if ($UnknownOwner) { $entries=@($entries | Where-Object Owner -EQ 'Unknown') }
    elseif ($Incomplete) { $entries=@($entries | Where-Object { !$_.Complete }) }
    elseif ($Orphaned) { $entries=@($entries | Where-Object Status -EQ 'Orphaned') }
    if ($action -eq 'backups') { ShowBackupEntries $entries; return }
    if ($action -eq 'prune') {
        if ($UnknownOwner) { $entries=@($entries | Where-Object Owner -EQ 'Unknown') }
        elseif ($Incomplete) { $entries=@($entries | Where-Object Owner -NE 'Other') }
        else {
            $entries=@($entries | Where-Object { $_.Complete -and $_.Owner -eq 'Current' })
            if ($Orphaned -or !$Site) { $entries=@($entries | Where-Object Status -EQ 'Orphaned') }
        }
        if ($Keep -ge 0) {
            if (!$Site) { throw '-Keep requires a specific site.' }
            $entries=@($entries | Select-Object -Skip $Keep)
        }
        if (!$entries.Count) { ShowText 'No matching backups.'; return }
        if ($All -or ($Site -and !$Pick)) { $selected=$entries; ShowBackupEntries $selected } else { $selected=@(SelectBackupEntries $entries) }
        if (!$selected.Count) { ShowText 'Cancelled.'; return }
        if (($Incomplete -or $UnknownOwner) -and ($selected | Where-Object Owner -EQ 'Unknown')) { ShowWarning 'Selected backups include unknown database ownership. Verify these folders before removal.' }
        if ($Preview) { ShowText 'Preview only. No backups removed.'; return }
        if (($Incomplete -or $UnknownOwner) -and ($selected | Where-Object Owner -EQ 'Unknown') -and $Yes) { throw 'Unknown-owner backups require interactive confirmation; omit -Yes.' }
        if (!$Yes -and (Read-Host 'Type PRUNE to permanently delete the selected backups') -ne 'PRUNE') { ShowText 'Cancelled.'; return }
        RemoveBackupEntries $selected -OnlyOrphaned:(!$Incomplete -and !$UnknownOwner -and ($Orphaned -or !$Site)) -OnlyIncomplete:$Incomplete -OnlyUnknown:$UnknownOwner
    }
}
