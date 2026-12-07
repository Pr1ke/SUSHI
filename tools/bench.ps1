<#
.SYNOPSIS
Benchmark (TECH section 10/11): runs a scenario in a window for N seconds and writes
out/bench/<scenario>.md with fps, frame ms, sim tick ms (average, p50, p99, max),
ticks dropped, entity counts and a comparison with the TECH section 11 budgets.

.DESCRIPTION
Runs the import pass first when .godot/ is missing or stale. Then starts the game
with `-- --scenario=<name> --bench=<seconds> --bench-warmup=<s> --bench-out=<file>
--sim-speed=<x>`; the game side is src/app/boot.gd (the Boot autoload) and
src/debug/bench/bench_probe.gd, which writes the report and quits.

The game runs in a real window at -Resolution (default 1920x1080, the TECH section 11
target) in real time, so the run takes about Warmup + Seconds + engine start.
The focus state is forced to ACTIVE for the run, so it measures the same with or
without focus. -Headless skips rendering (tick numbers only; fps is meaningless).

The budgets apply to the late_game scenario at 1x; other scenarios are listed
for reference. Exit code: 0 when the report was written, else non-zero
(1 for scenario errors, 124 on timeout).

.EXAMPLE
tools/bench.ps1 -Scenario empty
.EXAMPLE
tools/bench.ps1 -Scenario style_frame -Seconds 30 -Speed 4
.EXAMPLE
tools/bench.ps1 -Scenario stress_tanks -NoVsync -OutDir out/bench/no_tanks --no-tanks
#>
[CmdletBinding()]
param(
    # Scenario name (scenarios/<name>.json).
    [string]$Scenario = 'empty',
    # Seconds to measure, after the warm-up.
    [double]$Seconds = 10,
    # Seconds to run before measuring (shader compiles, caches).
    [double]$Warmup = 2,
    # Game speed during the run (1, 2, 4; up to 64 in debug builds).
    [double]$Speed = 1,
    # Window size, WxH.
    [string]$Resolution = '1920x1080',
    # Run without a window (sim tick numbers only).
    [switch]$Headless,
    # Output folder. Relative paths are from the repo root.
    [string]$OutDir = 'out/bench',
    # Force the import pass even if .godot/ looks up to date.
    [switch]$Import,
    # Turn vsync off, so frame times show the real cost (a 60 Hz monitor caps
    # every vsynced run at 60 fps).
    [switch]$NoVsync,
    # Kill the run after this many seconds (0 = no limit). Default: generous.
    [int]$TimeoutSec = 0,
    # Extra arguments for the game, placed after `--` (for example --no-tanks).
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$GameArgs = @()
)

# godot.ps1 (through common.ps1) sets its own $outDir, and PowerShell names are
# case-insensitive, so keep the requested folder under another name first.
$benchOut = $OutDir
. (Join-Path $PSScriptRoot 'godot.ps1')

if ($Seconds -le 0) {
    Write-Host '[bench] -Seconds must be more than 0.'
    exit 2
}

$null = Test-GodotVersion
Update-GodotImport -Force:$Import

if (-not [System.IO.Path]::IsPathRooted($benchOut)) { $benchOut = Join-Path $RepoRoot $benchOut }
$benchOut = [System.IO.Path]::GetFullPath($benchOut)
if (-not (Test-Path -LiteralPath $benchOut)) { New-Item -ItemType Directory -Path $benchOut | Out-Null }
$md = Join-Path $benchOut ("{0}.md" -f $Scenario)
if (Test-Path -LiteralPath $md) { Remove-Item -LiteralPath $md -Force }
if ($TimeoutSec -le 0) { $TimeoutSec = [int]($Warmup + $Seconds) + 120 }

$inv = [System.Globalization.CultureInfo]::InvariantCulture
$runArgs = @()
if ($Headless) { $runArgs += '--headless' } else { $runArgs += @('--resolution', $Resolution) }
if ($NoVsync -and -not $Headless) { $runArgs += @('--disable-vsync') }
$runArgs += @(
    '--',
    "--scenario=$Scenario",
    ('--bench=' + $Seconds.ToString($inv)),
    ('--bench-warmup=' + $Warmup.ToString($inv)),
    "--bench-out=$md",
    ('--sim-speed=' + $Speed.ToString($inv))
)
if ($GameArgs.Count -gt 0) { $runArgs += $GameArgs }

Write-Host "[bench] $GodotBin"
Write-Host ("[bench] scenario '{0}', {1} s after {2} s warm-up, speed {3}x{4}" -f $Scenario, $Seconds, $Warmup, $Speed,
    $(if ($Headless) { ', headless' } else { ", $Resolution" }))
$code = Invoke-Godot -Arguments $runArgs -TimeoutSec $TimeoutSec

if ($code -eq 0 -and -not (Test-Path -LiteralPath $md)) {
    Write-Host "[bench] the game exited 0 but wrote no report at $md"
    $code = 1
}
if ($code -eq 0) {
    Write-Host '[bench] PASS'
    Write-Host "[bench] report: $md"
} elseif ($code -eq 124) {
    Write-Host "[bench] FAIL: timed out after $TimeoutSec s"
} else {
    Write-Host "[bench] FAIL (exit code $code)"
}
exit $code
