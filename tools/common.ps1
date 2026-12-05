# Shared helpers for the tools/*.ps1 scripts. Dot-source it; don't run it directly.
#
# Compatibility rules for every script in tools/:
# - Windows PowerShell 5.1 (the default shell here): no `??`, `?:` or `&&`.
# - ASCII only. PowerShell 5.1 reads BOM-less files as ANSI, so non-ASCII breaks.
# - Don't redirect a native exe's stderr with 2>&1: in 5.1 that turns each line
#   into an error record and can abort the script.

Set-StrictMode -Version 2.0

# Repo root = the parent of tools/.
$RepoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path

# Optional, git-ignored per-machine overrides. It may set $env:GODOT_BIN or
# $env:BLENDER_BIN for this process, for example:
#   $env:GODOT_BIN = 'D:\Godot\Godot_v4.7.2-stable_win64_console.exe'
$LocalPathsFile = Join-Path $PSScriptRoot 'paths.local.ps1'
if (Test-Path -LiteralPath $LocalPathsFile) {
    . $LocalPathsFile
}

function Resolve-ToolExe {
    <#
    .SYNOPSIS
    Finds a tool executable. Order: the process env var, then the user-level env
    var (agent shells often don't inherit it), then a known install path. Throws
    a clear error listing everything it tried when none of them exists.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$EnvVar,
        [Parameter(Mandatory = $true)][string]$KnownPath,
        [Parameter(Mandatory = $true)][string]$DisplayName
    )
    $candidates = @(
        @{ Source = "`$env:$EnvVar (process)"; Path = [Environment]::GetEnvironmentVariable($EnvVar, 'Process') },
        @{ Source = "$EnvVar (user environment variable)"; Path = [Environment]::GetEnvironmentVariable($EnvVar, 'User') },
        @{ Source = 'known install path'; Path = $KnownPath }
    )
    $tried = @()
    foreach ($c in $candidates) {
        $raw = [string]$c.Path
        if ([string]::IsNullOrWhiteSpace($raw)) {
            $tried += "  - $($c.Source): not set"
            continue
        }
        $p = $raw.Trim().Trim('"')
        if (Test-Path -LiteralPath $p -PathType Leaf) {
            return $p
        }
        $tried += "  - $($c.Source): '$p' does not exist"
        if ($c.Source -ne 'known install path') {
            Write-Warning "$DisplayName`: $($c.Source) points at '$p', which does not exist. Trying the next option."
        }
    }
    throw ("$DisplayName executable not found. Tried, in order:`n" + ($tried -join "`n") +
        "`nFix: set $EnvVar to the full path of the executable, either as a user environment variable " +
        "or in tools/paths.local.ps1 (git-ignored).")
}

function ConvertTo-ArgumentString {
    <#
    .SYNOPSIS
    Joins arguments into one Windows command line, quoting where needed
    (Start-Process in PowerShell 5.1 joins an array without quoting anything).
    #>
    param([string[]]$Arguments)
    $parts = foreach ($a in $Arguments) {
        if ($a -eq '') {
            '""'
        } elseif ($a -notmatch '[\s"]') {
            $a
        } else {
            # MSVCRT rules: double the backslashes before a quote or the end, escape quotes.
            $escaped = [regex]::Replace($a, '(\\*)"', { param($m) $m.Groups[1].Value + $m.Groups[1].Value + '\"' })
            $escaped = [regex]::Replace($escaped, '(\\+)$', { param($m) $m.Groups[1].Value + $m.Groups[1].Value })
            '"' + $escaped + '"'
        }
    }
    return ($parts -join ' ')
}

function Invoke-NativeWithTimeout {
    <#
    .SYNOPSIS
    Runs an executable in this console (its output streams straight through),
    waits up to TimeoutSec (0 = no limit), and returns its exit code. On timeout
    it kills the whole process tree and returns 124.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [int]$TimeoutSec = 0
    )
    $argString = ConvertTo-ArgumentString -Arguments $Arguments
    $proc = Start-Process -FilePath $FilePath -ArgumentList $argString -NoNewWindow -PassThru
    # PowerShell 5.1 quirk: without touching Handle first, ExitCode stays empty after exit.
    $null = $proc.Handle
    if ($TimeoutSec -gt 0) {
        if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
            Write-Warning "Timed out after $TimeoutSec s; killing process tree $($proc.Id)."
            & taskkill.exe /T /F /PID $proc.Id | Out-Null
            $null = $proc.WaitForExit(10000)
            return 124
        }
    }
    $proc.WaitForExit()
    return [int]$proc.ExitCode
}
