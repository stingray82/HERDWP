# Pure selection logic shared by installer and distribution fixtures.
function SelectHerdWPRelease($Releases, [switch]$AllowPrerelease) {
    $eligible = @($Releases | Where-Object {
        $_ -and !$_.draft -and ($AllowPrerelease -or !$_.prerelease) -and
        ([string]$_.tag_name -cmatch '^v\d+\.\d+\.\d+(?:\.\d+)?$')
    })
    if (!$eligible.Count) { throw 'No eligible published HerdWP release found.' }
    $eligible | Sort-Object -Property @{Expression={ [version]$_.tag_name.Substring(1) }; Descending=$true} | Select-Object -First 1
}
