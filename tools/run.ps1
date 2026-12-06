<#
.SYNOPSIS
Runs the game in a window. Blocks until the window closes and returns Godot's exit code.

.DESCRIPTION
Runs the import pass first when .godot/ is missing or stale. -Scenario is passed
to the game as `-- --scenario=<name>`; the Boot autoload (src/app/boot.gd) builds
scenarios/<name>.json and starts its default camera preset. Pick another preset
with `--camera=<preset>` and a time of day with `--time=HH:MM`.
Any extra arguments are passed to the game after `--` too.

-Shot saves one screenshot of the main viewport and quits. The game side is
src/debug/shot_capture.gd (the ShotCapture autoload), which reads
`--shot=<path>`, `--shot-delay-frames=<n>` and `--quit`.

.EXAMPLE
tools/run.ps1
.EXAMPLE
tools/run.ps1 -Scenario style_frame
.EXAMPLE
tools/run.ps1 -Scenario style_frame -Shot out/screens/style_frame_tank.png --camera=tank
.EXAMPLE
tools/run.ps1 -QuitAfter 300
Opens the window, runs 300 frames and quits. Useful for smoke checks by agents.
.EXAMPLE
tools/run.ps1 -Shot out/screens/default.png
Waits 60 frames, saves the PNG (relative paths are from the repo root) and quits.
.EXAMPLE
tools/run.ps1 -Shot out/screens/rotated.png --cam-yaw-step=1 --cursor=center
Any other `--name=value` arguments go straight to the game. Write them after the named
parameters and without a bare `--`, which PowerShell rejects when run with -File.
#>
[CmdletBinding()]
param(
    # Scenario name, passed through as -- --scenario=<name>.
    [string]$Scenario = '',
    # Quit after this many frames (Godot --quit-after). 0 = run until the window is closed.
    [int]$QuitAfter = 0,
    # Force the import pass even if .godot/ looks up to date.
    [switch]$Import,
    # Save a screenshot to this PNG path, then quit. Relative paths are from the repo root.
    [string]$Shot = '',
    # Frames to wait before the screenshot. 0 = the game's default (60).
    [int]$ShotDelayFrames = 0,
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
$timeoutSec = 0
if ($Shot -ne '') {
    if (-not [System.IO.Path]::IsPathRooted($Shot)) { $Shot = Join-Path $RepoRoot $Shot }
    $userArgs += @("--shot=$Shot", '--quit')
    if ($ShotDelayFrames -gt 0) { $userArgs += "--shot-delay-frames=$ShotDelayFrames" }
    $timeoutSec = 300
}
if ($null -ne $GameArgs) { $userArgs += $GameArgs }
if ($userArgs.Count -gt 0) { $runArgs += @('--') + $userArgs }

Write-Host "[run] $GodotBin"
if ($runArgs.Count -gt 0) { Write-Host "[run] args: $($runArgs -join ' ')" }
$code = Invoke-Godot -Arguments $runArgs -TimeoutSec $timeoutSec
Write-Host "[run] exited with code $code"
if ($Shot -ne '') {
    if ($code -eq 0 -and (Test-Path -LiteralPath $Shot)) {
        Write-Host "[run] screenshot: $Shot"
    } else {
        Write-Host "[run] screenshot FAILED: $Shot"
        if ($code -eq 0) { $code = 1 }
    }
}
exit $code
