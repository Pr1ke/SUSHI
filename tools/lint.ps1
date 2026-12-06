<#
.SYNOPSIS
Warnings lint: every GDScript warning becomes an error, then every .gd file under
src/ and tests/ is compiled once. Exits non-zero when any script has a warning.

.DESCRIPTION
Headless runs don't print GDScript warnings (only the editor shows them), so
"no new warnings" can't be checked from tests.ps1. This script:
  1. runs the import pass when .godot/ is missing or stale;
  2. asks the engine for every debug/gdscript/warnings/* level setting and writes a
     temporary override.cfg at the repo root (git-ignored) that sets each one to
     2 (error), except return_value_discarded, which the project turns off on purpose;
  3. runs src/debug/lint/lint_runner.gd headless, which load()s every script under
     res://src and res://tests (not tests/fixtures);
  4. removes override.cfg again, even when the run fails or is interrupted;
  5. prints each problem as `path:line: message`.
A warning in one script also makes the scripts that depend on it fail with
"Failed to compile depended scripts"; fix the first file listed and run it again.
Silence a warning on purpose with @warning_ignore("<name>") on the statement.

The full log is out/logs/lint.log. Exit code: 0 clean, 1 problems found,
2 setup problem (for example an override.cfg that isn't ours), 124 timeout.

.EXAMPLE
tools/lint.ps1
#>
[CmdletBinding()]
param(
    # Force the import pass even if .godot/ looks up to date.
    [switch]$Import,
    # Kill each Godot run after this many seconds (0 = no limit).
    [int]$TimeoutSec = 600
)

. (Join-Path $PSScriptRoot 'godot.ps1')

$runner = 'res://src/debug/lint/lint_runner.gd'
$override = Join-Path $RepoRoot 'override.cfg'
$logDir = Join-Path $RepoRoot 'out\logs'
if (-not (Test-Path -LiteralPath $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
$logFile = Join-Path $logDir 'lint.log'
if (Test-Path -LiteralPath $logFile) { Remove-Item -LiteralPath $logFile -Force }

if (Test-Path -LiteralPath $override) {
    Write-Host "[lint] $override already exists. It is not ours: move it away and run again."
    exit 2
}

$null = Test-GodotVersion
# Import first, without the override: the import pass must not see warnings as errors.
Update-GodotImport -Force:$Import

Write-Host "[lint] $GodotBin"
$code = 0
$setupFailed = $false
try {
    $code = Invoke-Godot -TimeoutSec $TimeoutSec -Arguments @(
        '--headless', '-s', $runner, '--', "--lint-list-warnings=$override")
    if ($code -ne 0 -or -not (Test-Path -LiteralPath $override)) {
        Write-Host "[lint] could not write $override (exit code $code)"
        $setupFailed = $true
    } else {
        $code = Invoke-Godot -TimeoutSec $TimeoutSec -Arguments @(
            '--headless', '--log-file', $logFile, '-s', $runner, '--', '--lint-load')
    }
} finally {
    if (Test-Path -LiteralPath $override) { Remove-Item -LiteralPath $override -Force }
}
if ($setupFailed) { exit 2 }

# Pair each "SCRIPT ERROR: ..." line with the "at: GDScript::reload (res://...:N)" after it.
$problems = New-Object System.Collections.Generic.List[string]
$failedScripts = @()
$checked = ''
if (Test-Path -LiteralPath $logFile) {
    $lines = @(Get-Content -LiteralPath $logFile)
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = [string]$lines[$i]
        if ($line -match '^SCRIPT ERROR: (?:Parse|Compile) Error: (.*)$') {
            $message = $Matches[1].Replace(' (Warning treated as error.)', '')
            $where = '(unknown location)'
            if ($i + 1 -lt $lines.Count -and ([string]$lines[$i + 1]) -match '\((res://[^)]+)\)\s*$') {
                $where = $Matches[1] -replace '^res://', ''
            }
            $entry = "${where}: $message"
            if (-not $problems.Contains($entry)) { $problems.Add($entry) }
        } elseif ($line -match '^\[lint\] FAIL (.*)$') {
            $failedScripts += $Matches[1]
        } elseif ($line -match '^\[lint\] checked') {
            $checked = $line
        }
    }
} else {
    $problems.Add("Godot wrote no log at $logFile.")
}

Write-Host ''
if ($checked -ne '') { Write-Host $checked }
if ($problems.Count -gt 0) {
    Write-Host "[lint] $($problems.Count) problem(s):"
    foreach ($p in $problems) { Write-Host "  $p" }
}
foreach ($f in $failedScripts) {
    $rel = $f -replace '^res://', ''
    $listed = $false
    foreach ($p in $problems) { if ($p.StartsWith($rel)) { $listed = $true } }
    if (-not $listed) { Write-Host "  ${rel}: failed to compile (see out/logs/lint.log)" }
}

if ($code -eq 124) {
    Write-Host "[lint] FAIL: timed out after $TimeoutSec s"
    exit 124
}
if ($code -eq 0 -and $problems.Count -eq 0 -and $failedScripts.Count -eq 0) {
    Write-Host '[lint] PASS: no GDScript warnings'
    exit 0
}
Write-Host '[lint] FAIL (log: out/logs/lint.log)'
exit 1
