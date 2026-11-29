# No Herd or SQL needed; tests local project manifest and display redaction.
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'paths.ps1')
. (Join-Path $repo 'redaction.ps1')
. (Join-Path $repo 'local-sources.ps1')
. (Join-Path $repo 'management.ps1')
. (Join-Path $repo 'projects.ps1')
. (Join-Path $repo 'project-modes.ps1')
function Assert($ok,$message) { if (!$ok) { throw "FAIL: $message" }; Write-Host "PASS: $message" }
$settings=@{outputRedaction=@{enabled=$true;replacements=@(@{find='private.example';replace='example.com'},@{find='DEMO-SECRET';replace='[hidden]'})}}
InitRedaction $settings
$real='https://private.example/zip?key=DEMO-SECRET'
Assert ((MaskText $real) -ceq 'https://example.com/zip?key=[hidden]') 'Display substitutions'
Assert ($real -ceq 'https://private.example/zip?key=DEMO-SECRET') 'Original argument unchanged'
$NoRedaction=$true; InitRedaction $settings
Assert ((MaskText $real) -ceq $real) 'Disabled substitutions'
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('HerdWP project & '+[guid]::NewGuid().ToString('N'))
try {
    $theme=Join-Path $fixture 'herdwp-source/themes/demo'
    New-Item -ItemType Directory -Path $theme -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $theme 'style.css') -Value '/* Theme Name: Demo */'
    $m=@{format=1;wordpress=@{version='7.1.5';locale='en_GB'};php='8.4';database=@{tablePrefix='wp_'};environment=@{https=$true;debug=$true;permalinks='/%postname%/'};packages=@(@{kind='theme';slug='demo';entry='demo';version='1.0';active=$true;source='project'})}
    $file=Join-Path $fixture 'herdwp.project.json'
    $m | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $file
    Assert ((SettingPath $fixture (Get-Location).Path) -eq [IO.Path]::GetFullPath($fixture)) 'Absolute path with spaces and ampersand'
    Assert ((SettingPath 'herdwp-source' $fixture) -eq [IO.Path]::GetFullPath((Join-Path $fixture 'herdwp-source'))) 'Relative project path'
    $loaded=ReadProject $fixture
    Assert ($loaded.packages[0].slug -eq 'demo') 'Manifest and source loaded'
    $m.packages[0].slug='../outside'; $m | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $file
    $failed=$false; try { $null=ReadProject $fixture } catch { if ($_.Exception.Message -ne 'Invalid package identity.') { throw }; $failed=$true }
    Assert $failed 'Traversal rejected'
    $m.packages=@()
    $m | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $file
    $loaded=ReadProject $fixture
    Assert (@($loaded.packages).Count -eq 0) 'Empty project accepted'
    $plugin=Join-Path $fixture 'herdwp-source/plugins/demo'
    New-Item -ItemType Directory -Path $plugin -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $plugin 'demo.php') -Value '<?php /* Plugin Name: Demo */'
    $m.packages=@(@{kind='plugin';slug='demo';entry='demo/demo.php';version='1.0';active=$true;source='project'})
    $m | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $file
    $loaded=ReadProject $fixture
    Assert ($loaded.packages[0].kind -eq 'plugin') 'Plugin-only project accepted'
    $m.packages=@(@{kind='theme';slug='demo';entry='demo';version='1.0';active=$false;source='project'})
    $m | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $file
    $failed=$false; try { $null=ReadProject $fixture } catch { if ($_.Exception.Message -ne 'Project with installed themes requires exactly one active theme.') { throw }; $failed=$true }
    Assert $failed 'Installed themes without an active theme rejected'
    $theme2=Join-Path $fixture 'herdwp-source/themes/demo2'
    New-Item -ItemType Directory -Path $theme2 -Force | Out-Null
    $m.packages[0].active=$true
    $m.packages+=@{kind='theme';slug='demo2';entry='demo2';version='1.0';active=$true;source='project'}
    $m | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $file
    $failed=$false; try { $null=ReadProject $fixture } catch { if ($_.Exception.Message -ne 'Project with installed themes requires exactly one active theme.') { throw }; $failed=$true }
    Assert $failed 'Multiple active themes rejected'

} finally { if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force } }

$fixture=Join-Path ([IO.Path]::GetTempPath()) ('HerdWP archive '+[guid]::NewGuid().ToString('N'))
try {
    $path=Join-Path $fixture 'tree/demo'; New-Item -ItemType Directory -Path $path -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $path 'demo.php') -Value 'test'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip=Join-Path $fixture 'demo.zip'
    [IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $fixture 'tree'),$zip)
    $pkg=[pscustomobject]@{kind='plugin';slug='demo'}
    Assert ((TestArchivePackage $pkg $path $zip) -eq (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash) 'Exact cached archive match'
    foreach ($separator in @('/', '\')) {
        $zipName=if ($separator -eq '/') { 'forward.zip' } else { 'backward.zip' }
        $explicitZip=Join-Path $fixture $zipName
        $archive=[IO.Compression.ZipFile]::Open($explicitZip,[IO.Compression.ZipArchiveMode]::Create)
        try {
            $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,(Join-Path $path 'demo.php'),('demo'+$separator+'demo.php'))
        } finally { $archive.Dispose() }
        Assert ((TestArchivePackage $pkg $path $explicitZip) -eq (Get-FileHash -LiteralPath $explicitZip -Algorithm SHA256).Hash) "Archive separator $separator"
    }
    Add-Content -LiteralPath (Join-Path $path 'demo.php') -Value 'modified'
    Assert ($null -eq (TestArchivePackage $pkg $path $zip)) 'Modified package rejected'
} finally { if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force } }
