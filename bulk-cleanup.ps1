# Bulk deletion uses the same validated, backup-first operation as single deletion.
function SelectCleanupNames($eligible,[string]$named,[string]$selection,[switch]$Everything) {
    $eligible=@($eligible)
    if ($Everything) { if ($named) { throw 'Choose -Sites or -All, not both.' }; return $eligible }
    if ($named) {
        $result=@(foreach ($n in $named.Split(',')) { $n=$n.Trim(); if (!$n -or $eligible -cnotcontains $n) { throw "Site is not eligible: $n" }; $n })
        return @($result | Select-Object -Unique)
    }
    SelectNumberedItems $eligible $selection
}
function SelectNumberedItems($items,[string]$selection) {
    $items=@($items)
    if (!$selection) { return }
    if ($selection.Trim() -eq 'all') { return $items }
    $indices=@(foreach ($token in $selection.Split(',')) {
        if ($token.Trim() -notmatch '^(\d+)(?:\s*-\s*(\d+))?$') { throw 'Invalid selection. Use numbers or ranges, e.g. 1,3,5-8.' }
        $first=[int]$Matches[1]; $last=$first; if ($Matches[2]) { $last=[int]$Matches[2] }
        if ($first -lt 1 -or $last -lt $first -or $last -gt $items.Count) { throw 'Selection out of range.' }
        $first..$last
    })
    foreach ($n in @($indices | Select-Object -Unique)) { $items[$n-1] }
}
function BulkCleanup {
    AssertLocalPath $root
    if ($All -and $Sites) { throw 'Choose -Sites or -All, not both.' }
    if ($Yes -and !$All -and !$Sites) { throw '-Yes requires an explicit -Sites or -All selection.' }
    ShowText "Bulk cleanup: $root | 127.0.0.1:$port"
    $folders=@(Get-ChildItem -LiteralPath $root -Directory | Sort-Object Name)
    if ($Sites) { $requested=@($Sites.Split(',') | ForEach-Object { $_.Trim() }); $folders=@($folders | Where-Object { $requested -ccontains $_.Name }) }
    $eligible=@(foreach ($folder in $folders) {
        if (!(Test-Path -LiteralPath (Join-Path $folder.FullName 'wp-config.php') -PathType Leaf)) { continue }
        try { $i=CheckSite $folder.Name; $folder.Name } catch { ShowWarning "Skipping $($folder.Name): not validated for this database configuration." }
    })
    if (!$eligible.Count) { if ($Sites) { throw 'No eligible sites match this configuration.' }; ShowText 'No eligible sites.'; return }
    for ($i=0;$i -lt $eligible.Count;$i++) { ShowText ('{0,3}. {1}' -f ($i+1),$eligible[$i]) }
    $selection=''; if (!$All -and !$Sites) { $selection=Read-Host 'Select numbers or ranges (e.g. 1,3,5-8), all; Enter cancels' }
    $selected=@(SelectCleanupNames $eligible $Sites $selection -Everything:$All)
    if (!$selected.Count) { ShowText 'Cancelled.'; return }
    # Validate the complete selection before making any changes.
    foreach ($name in $selected) { $info=CheckSite $name; AssertTree $info.path }
    ShowText "Selected ($($selected.Count)): $($selected -join ', ')"
    ShowText "Files and databases will be deleted. Purge valid backups matching this database configuration for these site names: $Purge"
    if ($Preview) { ShowText 'Preview only. No changes made.'; return }
    if (!$Yes -and (Read-Host 'Type DELETE to confirm') -ne 'DELETE') { ShowText 'Cancelled.'; return }
    $failed=@(); $removed=@()
    foreach ($name in $selected) {
        try { RemoveManagedSite $name -SkipConfirmation -PurgeBackups:$Purge; $removed+=$name }
        catch { $failed+=$name; ShowWarning "Cleanup failed for ${name}: $($_.Exception.Message)" }
    }
    ShowText "Cleanup complete: $($removed.Count) succeeded, $($failed.Count) failed."
    if ($failed.Count) { throw "Inspect failed sites/backups before retrying: $($failed -join ', ')" }
}
