# Godot helper. Dot-source it from other tools scripts:
#     . (Join-Path $PSScriptRoot 'godot.ps1')
# Afterwards these exist in the caller's scope:
#     $RepoRoot              repo root (from common.ps1)
#     $GodotBin              path to the Godot *console* executable
#     Update-GodotImport     runs the editor import pass when .godot/ is missing or stale
#     Invoke-Godot           runs Godot with arguments, returns its exit code
#     Test-GodotVersion      warns when $GodotBin differs from the version pinned in project.godot
#
# GODOT_BIN resolution order: $env:GODOT_BIN, then the user-level GODOT_BIN, then
# the winget install path below. If it points at the GUI exe, the sibling
# *_console.exe is used instead, because only the console exe sends output to the terminal.

. (Join-Path $PSScriptRoot 'common.ps1')

$GodotKnownPath = Join-Path $env:LOCALAPPDATA ('Microsoft\WinGet\Packages\' +
    'GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe')

$GodotBin = Resolve-ToolExe -EnvVar 'GODOT_BIN' -KnownPath $GodotKnownPath -DisplayName 'Godot'
if ($GodotBin -notmatch '_console\.exe$') {
    $consoleExe = $GodotBin -replace '\.exe$', '_console.exe'
    if (Test-Path -LiteralPath $consoleExe -PathType Leaf) {
        $GodotBin = $consoleExe
    } else {
        Write-Warning "GODOT_BIN is not a *_console.exe; Godot's output may not reach this terminal."
    }
}

# Written into .godot/ after a successful import; see Update-GodotImport.
$GodotImportStampFile = Join-Path $RepoRoot '.godot\project_sushi_import.stamp'

function Get-PinnedGodotVersion {
    <# Returns the engine version pinned in project.godot ([project_sushi] engine/godot_version), or ''. #>
    $line = Select-String -LiteralPath (Join-Path $RepoRoot 'project.godot') -Pattern '^engine/godot_version="([^"]+)"' |
        Select-Object -First 1
    if ($null -eq $line) { return '' }
    return $line.Matches[0].Groups[1].Value
}

function Test-GodotVersion {
    <# Warns (doesn't fail) when $GodotBin is not the version pinned in project.godot. Returns $true on a match. #>
    $pinned = Get-PinnedGodotVersion
    $actual = (& $GodotBin --version | Select-Object -First 1)
    if ($null -eq $actual) { $actual = '' }
    $actual = ([string]$actual).Trim()
    if ($pinned -ne '' -and -not $actual.StartsWith($pinned)) {
        Write-Warning "Godot at '$GodotBin' reports '$actual', but project.godot pins '$pinned' (TECH section 1)."
        return $false
    }
    return $true
}

function Get-ProjectFingerprint {
    <#
    .SYNOPSIS
    A hash of every file Godot would scan: relative path, size and modified time.
    Skips dot-folders (.git, .godot) and any folder that holds a .gdignore file,
    which is the same rule Godot's own filesystem scan uses.
    #>
    $rootInfo = New-Object System.IO.DirectoryInfo $RepoRoot
    $prefixLength = $rootInfo.FullName.TrimEnd('\').Length + 1
    $lines = New-Object System.Collections.Generic.List[string]
    $stack = New-Object System.Collections.Generic.Stack[System.IO.DirectoryInfo]
    $stack.Push($rootInfo)
    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()
        if ([System.IO.File]::Exists((Join-Path $dir.FullName '.gdignore'))) { continue }
        foreach ($file in $dir.GetFiles()) {
            if ($file.Extension -eq '.md') { continue }   # docs never need a reimport
            $rel = $file.FullName.Substring($prefixLength)
            $lines.Add(('{0}|{1}|{2}' -f $rel, $file.Length, $file.LastWriteTimeUtc.Ticks))
        }
        foreach ($sub in $dir.GetDirectories()) {
            if (-not $sub.Name.StartsWith('.')) { $stack.Push($sub) }
        }
    }
    $lines.Sort([System.StringComparer]::Ordinal)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes(($lines -join "`n"))
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return [System.BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '')
    } finally {
        $sha.Dispose()
    }
}

function Update-GodotImport {
    <#
    .SYNOPSIS
    Runs `godot --headless --import` when .godot/ is missing (fresh clone or
    worktree) or when any project file was added, removed or changed since the
    last import. The import pass builds the class_name cache
    (.godot/global_script_class_cache.cfg) and the imported-asset cache that
    headless runs need; without it `extends GutTest` and new class_names fail.
    Throws if the import fails.
    #>
    param([switch]$Force)
    $godotDir = Join-Path $RepoRoot '.godot'
    $reason = ''
    if ($Force) {
        $reason = 'forced'
    } elseif (-not (Test-Path -LiteralPath (Join-Path $godotDir 'global_script_class_cache.cfg'))) {
        $reason = '.godot/ is missing or incomplete'
    } elseif (-not (Test-Path -LiteralPath $GodotImportStampFile)) {
        $reason = 'no import stamp'
    } else {
        $stored = ([string](Get-Content -LiteralPath $GodotImportStampFile -Raw)).Trim()
        if ($stored -ne (Get-ProjectFingerprint)) { $reason = 'project files changed since the last import' }
    }
    if ($reason -eq '') { return }

    Write-Host "[godot] Import pass ($reason)..."
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    # --quiet hides the (localized) progress spam; errors still print.
    $code = Invoke-NativeWithTimeout -FilePath $GodotBin -TimeoutSec 600 -Arguments @(
        '--headless', '--path', $RepoRoot, '--import', '--quiet')
    if ($code -ne 0) {
        throw "Godot import pass failed with exit code $code."
    }
    # Fingerprint after the import: it may have written new .uid / .import files.
    Set-Content -LiteralPath $GodotImportStampFile -Value (Get-ProjectFingerprint) -Encoding Ascii
    Write-Host ("[godot] Import pass done in {0:N1} s." -f $sw.Elapsed.TotalSeconds)
}

function Invoke-Godot {
    <#
    .SYNOPSIS
    Runs Godot on this project with the given arguments (--path is added for
    you). Output streams to the console. Returns the exit code (124 on timeout).
    #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Arguments,
        [int]$TimeoutSec = 0
    )
    $all = @('--path', $RepoRoot) + $Arguments
    return (Invoke-NativeWithTimeout -FilePath $GodotBin -Arguments $all -TimeoutSec $TimeoutSec)
}

# out/ is git-ignored, so a fresh checkout has no out/.gdignore. Create it so
# Godot never scans generated screenshots, logs and reports.
$outDir = Join-Path $RepoRoot 'out'
if (-not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir | Out-Null }
$outIgnore = Join-Path $outDir '.gdignore'
if (-not (Test-Path -LiteralPath $outIgnore)) { New-Item -ItemType File -Path $outIgnore | Out-Null }
