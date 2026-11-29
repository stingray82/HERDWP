$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
. (Join-Path $repo 'paths.ps1')
. (Join-Path $repo 'redaction.ps1')
. (Join-Path $repo 'local-sources.ps1')
. (Join-Path $repo 'management.ps1')
. (Join-Path $repo 'projects.ps1')
. (Join-Path $repo 'project-modes.ps1')
function Assert($ok,$message) { if (!$ok) { throw "FAIL: $message" }; Write-Host "PASS: $message" }
$c=[pscustomobject]@{projects=[pscustomobject]@{defaultPackMode='archives';defaultUnpackMode='flexible'}}
Assert ((GetPackMode) -eq 'archives') 'Config archive default'
$ManifestOnly=$true; Assert ((GetPackMode) -eq 'manifest') 'CLI pack override'; $ManifestOnly=$false
$Locked=$true; Assert ((GetUnpackMode) -eq 'locked') 'CLI unpack override'
Assert (TestCoreVersion '7.2-beta5') 'Beta version accepted'
Assert (TestCoreVersion '7.2-RC3') 'RC version accepted'
Assert (!(TestCoreVersion '../bad')) 'Unsafe core version rejected'
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('HerdWP modes '+[guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path $fixture | Out-Null
    $source=Join-Path $fixture 'source'; New-Item -ItemType Directory -Path $source | Out-Null
    Set-Content -LiteralPath (Join-Path $source 'demo.php') -Value 'test'
    Set-Content -LiteralPath (Join-Path $source '.env') -Value 'not copied'
    $p=[pscustomobject]@{kind='plugin';slug='demo';sourcePath='.';sourceFiles=@('demo.php')}
    $dest=Join-Path $fixture 'dest'
    CopyProjectSource (ProjectSourcePath $source $p) $dest $p
    Assert ((Test-Path -LiteralPath (Join-Path $dest 'demo.php')) -and !(Test-Path -LiteralPath (Join-Path $dest '.env'))) 'Repo source allowlist copied'
    $p.sourceFiles=@('../outside'); $failed=$false; try { AssertProjectSource $source $p } catch { if ($_.Exception.Message -ne 'Unsafe sourceFiles entry.') { throw }; $failed=$true }; Assert $failed 'Source traversal refused'
    $f=Join-Path $fixture 'archive.zip'; Set-Content -LiteralPath $f -Value 'fixture'
    $hash=(Get-FileHash -LiteralPath $f).Hash
    Assert ((GetEmbeddedArchive $fixture 'archive.zip' $hash) -eq $f) 'Embedded hash accepted'
    Add-Content -LiteralPath $f -Value 'tampered'; $failed=$false; try { $null=GetEmbeddedArchive $fixture 'archive.zip' $hash } catch { if ($_.Exception.Message -ne 'Embedded archive hash mismatch.') { throw }; $failed=$true }; Assert $failed 'Embedded hash mismatch rejected'
    $core=Join-Path $fixture 'core/wp-includes'; New-Item -ItemType Directory -Path $core -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $core 'version.php') -Value '$wp_version = ''7.2-beta5'';'
    AssertCoreVersion (Split-Path -Parent $core) '7.2-beta5'; Write-Host 'PASS: Core version check'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip=Join-Path $fixture 'core.zip'; [IO.Compression.ZipFile]::CreateFromDirectory((Split-Path -Parent $core),$zip)
    $cached=Join-Path $fixture '7.2-beta5'; $restored=RestoreProjectCore $zip $cached '7.2-beta5'
    Assert (Test-Path -LiteralPath (Join-Path $restored 'wp-includes/version.php')) 'Portable core extraction'
    $again=RestoreProjectCore $zip $cached '7.2-beta5'; Assert ($restored -eq $again) 'Portable core cache reuse'
    # Reproduce the deep WordPress library path that failed on Windows 5.1.
    $deep='wp-includes/php-ai-client/src/Providers/Models/TextToSpeechConversion/Contracts/TextToSpeechConversionOperationModelInterface.php'
    $deepRoot=Join-Path $fixture 'deep'; New-Item -ItemType Directory -Path $deepRoot | Out-Null
    $deepZip=Join-Path $fixture 'deep.zip'; Copy-Item -LiteralPath $zip -Destination $deepZip
    $archive=[IO.Compression.ZipFile]::Open($deepZip,[IO.Compression.ZipArchiveMode]::Update)
    try { $entry=$archive.CreateEntry($deep); $writer=New-Object IO.StreamWriter($entry.Open()); try { $writer.Write('deep fixture') } finally { $writer.Dispose() } } finally { $archive.Dispose() }
    $deepCached=Join-Path $deepRoot '7.2-beta5'
    $deepRestored=RestoreProjectCore $deepZip $deepCached '7.2-beta5'
    Assert ((Get-Content -LiteralPath (Join-Path $deepRestored $deep) -Raw) -eq 'deep fixture') 'Deep WordPress path extracted'
    Assert ((Split-Path -Leaf $deepRestored) -match '^7\.2-beta5-p[a-f0-9]{16}$') 'Compact portable cache name'
    Set-Content -LiteralPath (Join-Path $deepRestored $deep) -Value 'modified'
    $failed=$false; try { $null=RestoreProjectCore $deepZip $deepCached '7.2-beta5' } catch { if ($_.Exception.Message -ne 'Portable core cache differs; remove it manually.') { throw }; $failed=$true }; Assert $failed 'Modified compact cache refused'
    $longZip=Join-Path $fixture 'long.zip'; $archive=[IO.Compression.ZipFile]::Open($longZip,[IO.Compression.ZipArchiveMode]::Create)
    try { $null=$archive.CreateEntry(('a'*120)+'/'+('b'*120)+'/file.php') } finally { $archive.Dispose() }
    $longStage=Join-Path $fixture 'long-stage'; New-Item -ItemType Directory -Path $longStage | Out-Null
    $failed=$false; try { ExpandCheckedCoreZip $longZip $longStage } catch { if ($_.Exception.Message -notmatch 'Set cacheDirectory to a shorter absolute path') { throw }; $failed=$true }; Assert $failed 'Overlong core path reports actionable error'

    $bad=Join-Path $fixture 'bad.zip'; $a=[IO.Compression.ZipFile]::Open($bad,[IO.Compression.ZipArchiveMode]::Create); try { $null=$a.CreateEntry('../escape.php') } finally { $a.Dispose() }
    $stage=Join-Path $fixture 'bad-stage'; New-Item -ItemType Directory -Path $stage | Out-Null
    $failed=$false; try { ExpandCheckedCoreZip $bad $stage } catch { if ($_.Exception.Message -ne 'Unsafe core ZIP path.') { throw }; $failed=$true }; Assert $failed 'Core ZIP traversal rejected'
} finally { Remove-Item -LiteralPath $fixture -Recurse -Force }
