# Display-only substitutions. Never transform actual arguments or structured data.
function MaskText([string]$Text) {
    if (!$script:maskEnabled) { return $Text }
    foreach ($rule in $script:maskRules) { $Text=$Text.Replace([string]$rule.find,[string]$rule.replace) }
    return $Text
}
function InitRedaction($settings) {
    $script:maskEnabled=($settings.outputRedaction.enabled -eq $true -or $Redact) -and !$NoRedaction
    $script:maskRules=@()
    if ($script:maskEnabled) {
        foreach ($r in $settings.outputRedaction.replacements) {
            if (!$r.find -or $null -eq $r.replace) { throw 'Invalid output replacement rule.' }
            $script:maskRules += $r
        }
        $script:maskRules=@($script:maskRules | Sort-Object { ([string]$_.find).Length } -Descending)
    }
}
function ShowText($Message,[ConsoleColor]$ForegroundColor) {
    if ($PSBoundParameters.ContainsKey('ForegroundColor')) { Write-Host (MaskText ([string]$Message)) -ForegroundColor $ForegroundColor }
    else { Write-Host (MaskText ([string]$Message)) }
}
function ShowWarning($Message) { Write-Warning (MaskText ([string]$Message)) }
function ShowNative { process { ShowText ([string]$_) } }
function WP {
    # On Windows PS 5.1 stderr redirection may yield ErrorRecord objects.
    $ErrorActionPreference='Continue'
    & $script:php '-d' 'memory_limit=1024M' $script:phar @args 2>&1 | ShowNative
    CheckExit 'WP-CLI failed'
}
