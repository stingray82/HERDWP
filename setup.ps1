# Interactive first-run configuration. Never overwrites existing settings.
function InvokeHerdWPSetup([string]$Path) {
    if (!$Path) { $Path=Join-Path $env:LOCALAPPDATA 'HerdWP\herdwp.conf.json' }
    $Path=SettingPath $Path (Get-Location).Path
    if (Test-Path -LiteralPath $Path) { throw 'Configuration already exists. Use config upgrade or edit it directly.' }
    $null=Get-Command herd -ErrorAction Stop
    $phpExe=(& php -r 'echo PHP_BINARY;') -join ''
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $phpExe -PathType Leaf)) { throw 'Install and start Laravel Herd first.' }
    $cfg=ReadPrivateConfig (Join-Path $PSScriptRoot 'herdwp.conf.example.json')
    $root=Read-Host 'Herd parked folder [default: ~/Herd]'
    if ($root) { $cfg.herdRoot=SettingPath $root (Get-Location).Path }
    if (!(Test-Path -LiteralPath (SettingPath $cfg.herdRoot $PSScriptRoot) -PathType Container)) { throw 'Park an existing folder in Herd first.' }
    $ports=@(GetSetupDatabasePorts)
    if ($ports.Count) {
        Write-Host 'Detected database process listeners (SQL protocol verified; credentials not yet checked):'
        for ($i=0;$i -lt $ports.Count;$i++) { Write-Host ("  {0}. 127.0.0.1:{1}" -f ($i+1),$ports[$i]) }
        Write-Host '  M. Enter a port manually'
    }
    do {
        $port=3306
        if ($ports.Count) {
            $default=0; if ($ports -contains 3306) { $default=[array]::IndexOf($ports,3306) }
            $choice=Read-Host "Database service [default: $($default+1); M=manual; Q=cancel]"
            if ($choice -eq 'Q') { throw 'Setup cancelled.' }
            if (!$choice) { $choice=[string]($default+1) }
            if ($choice -ne 'M') {
                $n=0
                if (![int]::TryParse($choice,[ref]$n) -or $n -lt 1 -or $n -gt $ports.Count) { Write-Warning 'Invalid selection.'; continue }
                $port=$ports[$n-1]
            }
        } else { $choice='M' }
        if ($choice -eq 'M') {
            $p=Read-Host 'MySQL port [3306; Q=cancel]'; if ($p -eq 'Q') { throw 'Setup cancelled.' }; if (!$p) { $p='3306' }
            if (![int]::TryParse($p,[ref]$port) -or $port -lt 1 -or $port -gt 65535) { Write-Warning 'Invalid port.'; continue }
        }
        $cfg.database.port=$port
        $u=Read-Host 'Database username [root]'; $cfg.database.user=if ($u) { $u } else { 'root' }
        $cfg.database.password=ReadSetupSecret 'Database password (blank if none)'
        $payload=@{host='127.0.0.1';port=$port;user=$cfg.database.user;password=$cfg.database.password;name='wp_setup_probe';mode='ping'}
        $payload | ConvertTo-Json -Compress | & $phpExe (Join-Path $PSScriptRoot 'database.php') | Out-Host
        if ($LASTEXITCODE -eq 0) { break }
        Write-Warning 'Database connection failed. No configuration written.'
        if ((Read-Host 'Retry database settings? [Y/n]') -eq 'n') { throw 'Setup cancelled.' }
    } while ($true)
    do {
        $u=Read-Host 'WordPress admin username [admin]'; $cfg.admin.user=if ($u) { $u } else { 'admin' }
        $cfg.admin.email=Read-Host 'WordPress admin email'
        $cfg.admin.password=ReadSetupSecret 'WordPress admin password'
        $invalid=(!$cfg.admin.password -or $cfg.admin.password -eq 'CHANGE-ME' -or $cfg.admin.email -notmatch '^[^\s@]+@[^\s@]+\.[^\s@]+$' -or $cfg.admin.email -eq 'you@example.com')
        foreach ($v in @($cfg.admin.user,$cfg.admin.password,$cfg.admin.email,$cfg.database.user,$cfg.database.password)) { if ($v -match '["\r\n]') { $invalid=$true } }
        if (!$invalid) { break }
        Write-Warning 'Provide valid credentials without quotes or line breaks. If database credentials contain these characters, cancel and restart.'
        if ((Read-Host 'Retry admin settings? [Y/n]') -eq 'n') { throw 'Setup cancelled.' }
    } while ($true)
    $tools=Join-Path $env:LOCALAPPDATA 'HerdWP\tools'; $managedPhar=Join-Path $tools 'wp-cli.phar'
    do {
        $candidates=@(FindSetupPhars $managedPhar)
        for ($i=0;$i -lt $candidates.Count;$i++) { Write-Host ("  {0}. {1}" -f ($i+1),$candidates[$i]) }
        $custom=Read-Host 'WP-CLI: select a listed number, enter an existing PHAR path, DOWNLOAD official 2.12.0, or Q to cancel'
        if ($custom -eq 'Q') { throw 'Setup cancelled.' }
        try {
            if ($custom -ceq 'DOWNLOAD') {
                $phar=InstallSetupPhar $managedPhar
            } else {
                $n=0
                if (!$custom -and $candidates.Count) { $custom='1' }
                if ([int]::TryParse($custom,[ref]$n)) {
                    if ($n -lt 1 -or $n -gt $candidates.Count) { throw 'Invalid WP-CLI selection.' }
                    $phar=$candidates[$n-1]
                } elseif ($custom) { $phar=SettingPath $custom.Trim('"') (Get-Location).Path }
                else { throw 'Enter DOWNLOAD or an existing path.' }
            }
            if (!(Test-Path -LiteralPath $phar -PathType Leaf)) { throw 'WP-CLI PHAR not found.' }
            & $phpExe $phar --info | Out-Host
            if ($LASTEXITCODE -ne 0) { throw 'WP-CLI check failed.' }
            break
        } catch { Write-Warning $_.Exception.Message; if ((Read-Host 'Retry WP-CLI selection? [Y/n]') -eq 'n') { throw 'Setup cancelled.' } }
    } while ($true)
    $cfg.wpCliPhar=$phar
    $cfg.bundleDirectory=Join-Path $PSScriptRoot 'bundles'
    $cfg.localPackageSources.mappings=@(); $cfg.outputRedaction.replacements=@()
    $null=New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force
    $bytes=(New-Object Text.UTF8Encoding($false)).GetBytes(($cfg | ConvertTo-Json -Depth 30))
    $stream=[IO.File]::Open($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $stream.Write($bytes,0,$bytes.Length) } finally { $stream.Dispose() }
    Write-Host "Configuration saved: $Path. Contains local credentials; keep private."
    if ((Read-Host 'Run diagnostics now? [Y/n]') -ne 'n') {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'herdwp.ps1') doctor -Config $Path
        if ($LASTEXITCODE -ne 0) { Write-Warning 'Diagnostics failed. Configuration retained; rerun doctor after resolving the issue.' }
    }
}
function ReadSetupSecret([string]$Prompt) {
    $secret=Read-Host $Prompt -AsSecureString
    $ptr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr); $secret.Dispose() }
}

# MySQL classic protocol sends a greeting immediately; X Protocol does not.
function TestSetupSqlPort([int]$Port) {
    $client=New-Object Net.Sockets.TcpClient
    try {
        $pending=$client.BeginConnect('127.0.0.1',$Port,$null,$null)
        try { if (!$pending.AsyncWaitHandle.WaitOne(500)) { return $false }; $client.EndConnect($pending) } finally { $pending.AsyncWaitHandle.Close() }
        $stream=$client.GetStream(); $stream.ReadTimeout=700
        $header=New-Object byte[] 5; $offset=0
        while ($offset -lt 5) { $read=$stream.Read($header,$offset,5-$offset); if (!$read) { return $false }; $offset+=$read }
        return ($header[3] -eq 0 -and $header[4] -eq 10)
    } catch { return $false } finally { $client.Close() }
}
function GetSetupDatabasePorts {
    try {
        $processes=@(Get-CimInstance Win32_Process | Where-Object Name -in @('mysqld.exe','mariadbd.exe'))
        $ports=@(Get-NetTCPConnection -State Listen | Where-Object { $_.OwningProcess -in $processes.ProcessId } | Select-Object -ExpandProperty LocalPort -Unique | Sort-Object)
        foreach ($port in $ports) { if (TestSetupSqlPort $port) { [int]$port } }
    } catch { Write-Warning 'Automatic database discovery unavailable. Enter a port manually.' }
}
function FindSetupPhars([string]$Managed) {
    $paths=@($Managed,(Join-Path $PSScriptRoot 'wp-cli.phar'),(Join-Path $env:USERPROFILE 'wp-cli.phar'))
    foreach ($dir in ($env:PATH -split ';')) {
        if (!$dir) { continue }
        try { $paths+=Join-Path ([Environment]::ExpandEnvironmentVariables($dir.Trim('"'))) 'wp-cli.phar' } catch { continue }
    }
    $paths | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | ForEach-Object { (Resolve-Path -LiteralPath $_).Path } | Select-Object -Unique
}
function ReadSetupSha512([string]$Path) {
    # Read the actual downloaded file, not a response object that can contain bytes.
    $text=[IO.File]::ReadAllText($Path).Trim()
    $m=[regex]::Match($text,'\A([0-9a-fA-F]{128})(?:[ \t]+\*?wp-cli-2\.12\.0\.phar)?\z')
    if (!$m.Success) { throw 'Invalid WP-CLI SHA512 checksum file (expected one digest for wp-cli-2.12.0.phar).' }
    return $m.Groups[1].Value.ToUpperInvariant()
}
function AssertSetupPharHash([string]$Phar,[string]$Checksum) {
    $expected=ReadSetupSha512 $Checksum
    $actual=(Get-FileHash -LiteralPath $Phar -Algorithm SHA512).Hash
    if ($actual -ne $expected) { throw "WP-CLI checksum mismatch. Expected: $expected; calculated: $actual. Download discarded." }
}
function InstallSetupPhar([string]$Destination) {
    if (Test-Path -LiteralPath $Destination) { throw 'Managed PHAR already exists. Select it or move it aside explicitly before downloading again.' }
    $null=New-Item -ItemType Directory -Path (Split-Path -Parent $Destination) -Force
    $tmp=$Destination+'.tmp-'+[guid]::NewGuid().ToString('N'); $sum=$tmp+'.sha512'
    $base='https://github.com/wp-cli/wp-cli/releases/download/v2.12.0/wp-cli-2.12.0.phar'
    $oldProtocol=[Net.ServicePointManager]::SecurityProtocol
    try {
        [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -UseBasicParsing -Uri $base -OutFile $tmp
        Invoke-WebRequest -UseBasicParsing -Uri ($base+'.sha512') -OutFile $sum
        AssertSetupPharHash $tmp $sum
        [IO.File]::Move($tmp,$Destination)
        return $Destination
    } finally {
        [Net.ServicePointManager]::SecurityProtocol=$oldProtocol
        foreach ($file in @($tmp,$sum)) { if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force } }
    }
}
