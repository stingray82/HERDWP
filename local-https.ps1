function HerdTrustEnabled { return ($null -eq $c.localHttps -or $null -eq $c.localHttps.trustHerdCA -or [bool]$c.localHttps.trustHerdCA) }
function HerdCAPath {
    $raw=if ($c.localHttps.caCertificate) { $c.localHttps.caCertificate } else { '%USERPROFILE%\.config\herd\config\valet\CA\LaravelValetCASelfSigned.crt' }
    SettingPath $raw $base
}
function HerdCAAvailable {
    $ca=HerdCAPath; AssertLocalPath $ca
    if ([IO.Path]::GetExtension($ca) -notin @('.crt','.pem','.cer')) { return $false }
    if (!(Test-Path -LiteralPath $ca -PathType Leaf)) { return $false }
    $pem=[IO.File]::ReadAllText($ca)
    return ($pem -match '-----BEGIN CERTIFICATE-----' -and $pem -notmatch 'PRIVATE KEY')
}
function ShowHerdTrustStatus {
    ShowText "Local HTTPS trust enabled: $(HerdTrustEnabled)"
    ShowText "Herd CA: $(HerdCAPath)"
    ShowText "Public CA file available: $(HerdCAAvailable)"
}
function SetHerdTrust($path,[switch]$Remove,[switch]$Required) {
    AssertLocalPath $path
    $folder=Join-Path $path 'wp-content\mu-plugins'; $dest=Join-Path $folder 'herdwp-local-https.php'
    AssertLocalPath $dest
    $exists=Test-Path -LiteralPath $dest
    if ($exists -and (!(Test-Path -LiteralPath $dest -PathType Leaf) -or !([IO.File]::ReadAllText($dest).Contains('// HERDWP-MANAGED-LOCAL-HTTPS')))) { throw 'Refusing to overwrite an unmanaged HTTPS plugin.' }
    if ($Remove -or !(HerdTrustEnabled)) { if ($exists) { Remove-Item -LiteralPath $dest -Force }; return }
    if (!(HerdCAAvailable)) { if ($exists) { Remove-Item -LiteralPath $dest -Force }; if ($Required) { throw 'Herd public CA unavailable. Run herdwp ssl status.' }; ShowWarning 'Herd public CA unavailable; local HTTPS trust not installed.'; return }
    if ($c.tld -notin @('test','localhost','local','internal','invalid','example')) { if ($exists) { Remove-Item -LiteralPath $dest -Force }; if ($Required) { throw 'CA trust requires a reserved local TLD (test, localhost, local, internal, invalid, example).' }; ShowWarning 'Local CA trust skipped for non-local TLD.'; return }
    $data=@{ca=(HerdCAPath);tld=[string]$c.tld} | ConvertTo-Json -Compress
    $encoded=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($data))
    $template=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'local-https.php'))
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    [IO.File]::WriteAllText($dest,$template.Replace('__HERDWP_CONFIG__',$encoded),(New-Object Text.UTF8Encoding($false)))
    ShowText 'Local HTTPS trust configured (verification enabled).'
}
function SSLAction {
    if ($Bundle -eq 'status') { ShowHerdTrustStatus; return }
    if ($Bundle -notin @('trust','remove','check')) { throw 'Usage: herdwp ssl status | trust <site> | trust -All | remove <site> | check <source> -Peer <target>' }
    if ($c.database.host -ne '127.0.0.1') { throw 'Local database only.' }
    $root=SettingPath $c.herdRoot $base; $port=[int]$c.database.port; $script:phar=SettingPath $c.wpCliPhar $base
    if ($Bundle -eq 'check') {
        if (!$Target -or !$Peer -or $All) { throw 'Usage: herdwp ssl check <source> -Peer <target>' }
        $peerInfo=OpenDeveloperSite $Peer; $i=OpenDeveloperSite $Target
        if (!$peerInfo.url.StartsWith('https://')) { throw 'Peer must use HTTPS.' }
        WP eval-file (Join-Path $PSScriptRoot 'ssl-check.php') $peerInfo.url "--path=$($i.path)"; return
    }
    if ($Bundle -eq 'trust' -and !(HerdTrustEnabled)) { throw 'Local HTTPS trust disabled in configuration.' }
    if ($All -and $Target) { throw 'Specify a site or -All, not both.' }
    if (!$All -and !$Target) { throw 'Specify a site or -All.' }
    $names=if ($All) { @(Get-ChildItem -LiteralPath $root -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'wp-config.php') -PathType Leaf } | ForEach-Object Name) } else { @($Target) }
    $failed=$false
    foreach ($name in $names) { try { $i=OpenDeveloperSite $name; SetHerdTrust $i.path -Remove:($Bundle -eq 'remove') -Required; ShowText "SSL $Bundle : $name" } catch { $failed=$true; ShowWarning "$name : $($_.Exception.Message)" } }
    if ($failed) { throw 'One or more site SSL operations failed.' }
}
