<#
.SYNOPSIS
Runs the game in a window. Blocks until the window closes and returns Godot's exit code.

.DESCRIPTION
Runs the import pass first when .godot/ is missing or stale. -Scenario is passed
to the game as `-- --scenario=<name>` (the boot code that reads it lands in M0-08).
Any extra arguments are passed to the game after `--` too.

.EXAMPLE
tools/run.ps1
.EXAMPLE
tools/run.ps1 -Scenario style_frame
.EXAMPLE
tools/run.ps1 -QuitAfter 300
Opens the window, runs 300 frames and quits. Useful for smoke checks by agents.
#>
[CmdletBinding()]
param(
    # Scenario name, passed through as -- --scenario=<name>.
    [string]$Scenario = '',
    # Quit after this many frames (Godot --quit-after). 0 = run until the window is closed.
    [int]$QuitAfter = 0,
    # Force the import pass even if .godot/ looks up to date.
    [switch]$Import,
    # Extra arguments for the game, placed after `--`.
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$GameArgs = @()
)

. (Join-Path $PSScriptRoot 'godot.ps1')

$null = Test-GodotVersion
Update-GodotImport -Force:$Import

$runArgs = @()
if ($QuitAfter -gt 0) { $runArgs += @('--quit-after', [string]$QuitAfter) }

$userArgs = @()
if ($Scenario -ne '') { $userArgs += "--scenario=$Scenario" }
if ($null -ne $GameArgs) { $userArgs += $GameArgs }
if ($userArgs.Count -gt 0) { $runArgs += @('--') + $userArgs }

Write-Host "[run] $GodotBin"
if ($runArgs.Count -gt 0) { Write-Host "[run] args: $($runArgs -join ' ')" }
$code = Invoke-Godot -Arguments $runArgs
Write-Host "[run] exited with code $code"
exit $code
