<#
.SYNOPSIS
Headless balance run (TECH section 10): runs a scenario for N game days as fast as
the sim can step and writes per-hour metrics as CSV plus a markdown summary.

.DESCRIPTION
Runs the import pass first when .godot/ is missing or stale. Then starts Godot
headless with `-- --scenario=<name> --headless-run=<days>`; the game side is
src/app/boot.gd (the Boot autoload) and src/debug/balance/balance_run.gd.
The sim is stepped directly, tick by tick, with no real-time pacing and no rendering.

Columns come from every MetricSource under src/ (src/debug/metrics/): run_hour, then
tick, day, hour, coins for now. Later tasks add sources; nothing here changes.

Outputs: out/balance/<scenario>_<stamp>.csv (one row per game hour) and .md (summary).
Exit code: 0 when the scenario built cleanly and the run finished, else non-zero
(1 for scenario errors or rejected commands, 124 on timeout).

.EXAMPLE
tools/balance.ps1 -Scenario empty -Days 1
Writes 24 rows.
.EXAMPLE
tools/balance.ps1 -Scenario style_frame -Days 7
#>
[CmdletBinding()]
param(
    # Scenario name (scenarios/<name>.json).
    [string]$Scenario = 'empty',
    # Game days to run.
    [int]$Days = 1,
    # Output folder. Relative paths are from the repo root.
    [string]$OutDir = 'out/balance',
    # Force the import pass even if .godot/ looks up to date.
    [switch]$Import,
    # Kill the run after this many seconds (0 = no limit).
    [int]$TimeoutSec = 3600
)

# godot.ps1 (through common.ps1) sets its own $outDir, and PowerShell names are
# case-insensitive, so keep the requested folder under another name first.
$balanceOut = $OutDir
. (Join-Path $PSScriptRoot 'godot.ps1')

if ($Days -lt 1) {
    Write-Host '[balance] -Days must be 1 or more.'
    exit 2
}

$null = Test-GodotVersion
Update-GodotImport -Force:$Import

if (-not [System.IO.Path]::IsPathRooted($balanceOut)) { $balanceOut = Join-Path $RepoRoot $balanceOut }
$balanceOut = [System.IO.Path]::GetFullPath($balanceOut)
if (-not (Test-Path -LiteralPath $balanceOut)) { New-Item -ItemType Directory -Path $balanceOut | Out-Null }
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$csv = Join-Path $balanceOut ("{0}_{1}.csv" -f $Scenario, $stamp)
$md = Join-Path $balanceOut ("{0}_{1}.md" -f $Scenario, $stamp)

$runArgs = @(
    '--headless',
    '--',
    "--scenario=$Scenario",
    "--headless-run=$Days",
    "--balance-out=$balanceOut",
    "--balance-stamp=$stamp"
)

Write-Host "[balance] $GodotBin"
Write-Host "[balance] scenario '$Scenario', $Days game day(s)"
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$code = Invoke-Godot -Arguments $runArgs -TimeoutSec $TimeoutSec
$sw.Stop()

if ($code -eq 0 -and -not ((Test-Path -LiteralPath $csv) -and (Test-Path -LiteralPath $md))) {
    Write-Host "[balance] the game exited 0 but wrote no report at $csv"
    $code = 1
}
if ($code -eq 0) {
    $rows = @(Get-Content -LiteralPath $csv).Count - 1
    Write-Host ("[balance] PASS: {0} rows in {1:N1} s" -f $rows, $sw.Elapsed.TotalSeconds)
    Write-Host "[balance] csv:     $csv"
    Write-Host "[balance] summary: $md"
} elseif ($code -eq 124) {
    Write-Host "[balance] FAIL: timed out after $TimeoutSec s"
} else {
    Write-Host "[balance] FAIL (exit code $code)"
}
exit $code
