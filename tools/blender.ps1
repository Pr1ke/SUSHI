# Blender helper. Dot-source it from other tools scripts:
#     . (Join-Path $PSScriptRoot 'blender.ps1')
# Afterwards these exist in the caller's scope:
#     $RepoRoot      repo root (from common.ps1)
#     $BlenderBin    path to blender.exe
#     Invoke-Blender runs Blender with arguments, returns its exit code
#
# BLENDER_BIN resolution order: $env:BLENDER_BIN, then the user-level
# BLENDER_BIN, then the default Blender 5.3 install path below.

. (Join-Path $PSScriptRoot 'common.ps1')

$BlenderKnownPath = Join-Path $env:ProgramFiles 'Blender Foundation\Blender 5.3\blender.exe'

$BlenderBin = Resolve-ToolExe -EnvVar 'BLENDER_BIN' -KnownPath $BlenderKnownPath -DisplayName 'Blender'

function Invoke-Blender {
    <#
    .SYNOPSIS
    Runs Blender with the given arguments, for example
    @('--background', '--factory-startup', '--python', 'asset_src/blender/x.py').
    Output streams to the console. Returns the exit code (124 on timeout).
    #>
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [int]$TimeoutSec = 0
    )
    return (Invoke-NativeWithTimeout -FilePath $BlenderBin -Arguments $Arguments -TimeoutSec $TimeoutSec)
}
