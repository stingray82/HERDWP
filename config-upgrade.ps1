# Add missing optional settings only. Never replace an existing value.
function MergeMissingSettings($settings,$defaults,[string]$prefix='') {
    foreach ($prop in $defaults.PSObject.Properties) {
        $name=$prop.Name; $key=$prefix+$name; $existing=$settings.PSObject.Properties[$name]
        if ($null -eq $existing) { $settings | Add-Member NoteProperty $name $prop.Value; $key }
        elseif ($existing.Value -is [pscustomobject] -and $prop.Value -is [pscustomobject]) { MergeMissingSettings $existing.Value $prop.Value ($key+'.') }
    }
}
function UpgradeConfigFile($path,[switch]$PreviewOnly) {
    AssertLocalPath $path
    $original=[IO.File]::ReadAllText($path); AssertUniqueConfigKeys $original; $settings=$original | ConvertFrom-Json
    if ($settings -isnot [pscustomobject]) { throw 'Config must be a JSON object.' }
    # Only optional settings; no placeholder credentials, paths, or repository URLs.
    $defaults=@'
{"localHttps":{"trustHerdCA":true,"caCertificate":"%USERPROFILE%\\.config\\herd\\config\\valet\\CA\\LaravelValetCASelfSigned.crt"},"autoLogin":false,"mysqlPath":"","mysqldumpPath":"","compressBackups":false,"phpVersion":"","outputRedaction":{"enabled":false,"replacements":[]},"localPackageSources":{"enabled":false,"fallbackToRemote":false,"mappings":[]},"projects":{"defaultPackMode":"manifest","defaultUnpackMode":"locked","generateGitignore":true,"privatePackages":{}},"testing":{"checks":["core-installed","php-version","plugin-active","php-syntax","bootstrap","debug-log"],"maxEnvironments":12,"cleanupOnSuccess":false}}
'@ | ConvertFrom-Json
    $defaults | Add-Member NoteProperty backupDirectory '%LOCALAPPDATA%\HerdWP\backups'
    $defaults | Add-Member NoteProperty packageVaultDirectory '%LOCALAPPDATA%\HerdWP\package-vault'
    $cacheDefault=if ($settings.cacheDirectory) { Join-Path (Split-Path -Parent (SettingPath $settings.cacheDirectory (Split-Path -Parent $path))) 'package-cache' } else { '%LOCALAPPDATA%\HerdWP\package-cache' }
    $defaults | Add-Member NoteProperty packageCacheDirectory $cacheDefault
    $changes=@(MergeMissingSettings $settings $defaults)
    if (!$changes.Count) { ShowText 'Configuration already up to date.'; return }
    foreach ($key in $changes) { ShowText "Missing setting: $key" }
    if ($PreviewOnly) { return }
    $suffix=[guid]::NewGuid().ToString('N'); $temp=$path+'.tmp-'+$suffix; $backup=$path+'.bak-'+$suffix
    try {
        WriteProjectJson $temp $settings
        $null=Get-Content -LiteralPath $temp -Raw | ConvertFrom-Json
        if ([IO.File]::ReadAllText($path) -cne $original) { throw 'Configuration changed during upgrade.' }
        [IO.File]::Replace($temp,$path,$backup)
        ShowText "Configuration upgraded. Backup: $backup"
    } finally { if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force } }
}
