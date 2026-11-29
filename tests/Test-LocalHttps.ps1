$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
foreach ($file in @('paths.ps1','redaction.ps1','local-sources.ps1','local-https.ps1')) { . (Join-Path $repo $file) }
function Assert($ok,$message) { if (!$ok) { throw "FAIL: $message" }; Write-Host "PASS: $message" }
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('hwp-ssl-'+[guid]::NewGuid().ToString('N'))
try {
    $base=$fixture; $site=Join-Path $fixture 'site'; New-Item -ItemType Directory -Path (Join-Path $site 'wp-content') -Force | Out-Null
    $c=[pscustomobject]@{tld='test'}
    Assert (HerdTrustEnabled) 'Local CA trust enabled by default'
    $ca=Join-Path $fixture 'test.crt'; [IO.File]::WriteAllText($ca,'-----BEGIN CERTIFICATE----- fixture -----END CERTIFICATE-----')
    $c | Add-Member NoteProperty localHttps ([pscustomobject]@{trustHerdCA=$true;caCertificate=$ca})
    SetHerdTrust $site -Required
    $dest=Join-Path $site 'wp-content\mu-plugins\herdwp-local-https.php'
    $text=[IO.File]::ReadAllText($dest)
    Assert ($text.Contains('// HERDWP-MANAGED-LOCAL-HTTPS') -and !$text.Contains('__HERDWP_CONFIG__')) 'Managed MU plugin generated'
    $match=[regex]::Match($text,"base64_decode\('([^']+)'\)")
    $cfg=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($match.Groups[1].Value)) | ConvertFrom-Json
    Assert ($cfg.ca -eq $ca -and $cfg.tld -eq 'test') 'Machine-specific CA path encoded'
    SetHerdTrust $site -Remove
    Assert (!(Test-Path -LiteralPath $dest)) 'Managed plugin removal'
    [IO.File]::WriteAllText($dest,'<?php // custom plugin')
    $blocked=$false; try { SetHerdTrust $site -Required } catch { $blocked=$_.Exception.Message -match 'unmanaged' }
    Assert ($blocked -and [IO.File]::ReadAllText($dest) -eq '<?php // custom plugin') 'Unmanaged plugin protected'
    Remove-Item -LiteralPath $dest
    $c.localHttps.trustHerdCA=$false; SetHerdTrust $site
    Assert (!(Test-Path -LiteralPath $dest)) 'Opt-out respected'
    $c.localHttps.trustHerdCA=$true; [IO.File]::WriteAllText($ca,'-----BEGIN PRIVATE KEY-----')
    Assert (!(HerdCAAvailable)) 'Private key refused'
    $blocked=$false; try { SetHerdTrust $site -Required } catch { $blocked=$_.Exception.Message -match 'unavailable' }; Assert $blocked 'Explicit trust fails if CA unavailable'
} finally { Remove-Item -LiteralPath $fixture -Recurse -Force }
