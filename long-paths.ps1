# Load lazily; no Windows API calls are made by help/config-only commands.
function InitializeLongPaths {
    if ('HerdWPFiles' -as [type]) { return }
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -Path (Join-Path $PSScriptRoot 'long-paths.cs') -ReferencedAssemblies @('System.dll','System.Core.dll','System.IO.Compression.dll') -ErrorAction Stop
}
function GetSafeTree($path) { InitializeLongPaths; [HerdWPFiles]::Scan([string]$path) }
function CopySafeTree($from,$to,[switch]$SkipLogin) { InitializeLongPaths; [HerdWPFiles]::CopyTree([string]$from,[string]$to,[bool]$SkipLogin) }
function RemoveSafeTree($path) { InitializeLongPaths; [HerdWPFiles]::RemoveTree([string]$path) }
