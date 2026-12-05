<#
.SYNOPSIS
Runs the GUT unit and integration tests headless. Exits non-zero on any failure.

.DESCRIPTION
Runs the import pass first when .godot/ is missing or stale (fresh clones and
worktrees need it for class_name lookups). Then runs every test_*.gd under
res://tests, recursively. Output streams to the console and is also written to
out/logs/test.log.

Besides failing tests, the run fails when a script doesn't parse. GUT on its
own only warns ("Ignoring script ...") and exits 0 in that case, so this script
checks the log for parse errors.

.EXAMPLE
tools/test.ps1
.EXAMPLE
tools/test.ps1 -Filter clock
Only test scripts whose file name contains "clock".
.EXAMPLE
tools/test.ps1 -Filter clock -Test rollover
Only tests whose name contains "rollover", inside scripts matching "clock".
#>
[CmdletBinding()]
param(
    # Only run test scripts whose file name contains this text (GUT -gselect).
    [string]$Filter = '',
    # Only run test functions whose name contains this text (GUT -gunit_test_name).
    [string]$Test = '',
    # Root folder to search for tests, as a res:// path.
    [string]$Dir = 'res://tests',
    # Force the import pass even if .godot/ looks up to date.
    [switch]$Import,
    # Kill the run after this many seconds (0 = no limit).
    [int]$TimeoutSec = 900,
    # Keep GUT's ANSI colours (off by default so logs stay readable for agents).
    [switch]$Color
)

. (Join-Path $PSScriptRoot 'godot.ps1')

$null = Test-GodotVersion
Update-GodotImport -Force:$Import

$logDir = Join-Path $RepoRoot 'out\logs'
if (-not (Test-Path -LiteralPath $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
$logFile = Join-Path $logDir 'test.log'
if (Test-Path -LiteralPath $logFile) { Remove-Item -LiteralPath $logFile -Force }

$gutArgs = @(
    '--headless',
    '--log-file', $logFile,
    '-s', 'res://addons/gut/gut_cmdln.gd',
    "-gdir=$Dir",
    '-ginclude_subdirs',
    '-gexit',
    '-gconfig='   # ignore any .gutconfig.json; everything is set here
)
if (-not $Color) { $gutArgs += '-gdisable_colors' }
if ($Filter -ne '') { $gutArgs += "-gselect=$Filter" }
if ($Test -ne '') { $gutArgs += "-gunit_test_name=$Test" }

Write-Host "[test] $GodotBin"
Write-Host "[test] GUT: $Dir (recursive)$(if ($Filter) { ", scripts matching '$Filter'" })$(if ($Test) { ", tests matching '$Test'" })"
$code = Invoke-Godot -Arguments $gutArgs -TimeoutSec $TimeoutSec

# GUT skips test scripts that fail to parse and still exits 0. Catch that here.
$problems = @()
if (Test-Path -LiteralPath $logFile) {
    $patterns = @(
        'SCRIPT ERROR: (Parse|Compile) Error',
        'Failed to load script',
        'Ignoring script .* because it does not extend GutTest'
    )
    $problems = @(Select-String -LiteralPath $logFile -Pattern $patterns | ForEach-Object { $_.Line.Trim() })
    if ($code -eq 0 -and -not (Select-String -LiteralPath $logFile -Pattern '^Tests\s+[1-9]' -Quiet)) {
        $problems += 'No tests ran. Check -Dir / -Filter / -Test.'
    }
} else {
    $problems += "Godot wrote no log at $logFile."
}

if ($problems.Count -gt 0) {
    Write-Host ''
    Write-Host '[test] Problems found outside GUT''s own pass/fail count:'
    $problems | Select-Object -Unique | ForEach-Object { Write-Host "  $_" }
    if ($code -eq 0) { $code = 1 }
}

Write-Host ''
if ($code -eq 0) {
    Write-Host '[test] PASS'
} elseif ($code -eq 124) {
    Write-Host "[test] FAIL: timed out after $TimeoutSec s (log: out/logs/test.log)"
} else {
    Write-Host "[test] FAIL (exit code $code, log: out/logs/test.log)"
}
exit $code
