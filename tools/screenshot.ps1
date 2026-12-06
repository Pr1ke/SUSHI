<#
.SYNOPSIS
Renders a scenario to PNG in a real window (TECH section 10) and quits.

.DESCRIPTION
Builds scenarios/<Scenario>.json, simulates a 200-tick warm-up so things look
alive, sets the clock to -Time (default: the scenario's own "time"), points the
camera at the -Camera preset (default: the scenario's default_camera), waits a
fixed number of frames for shaders to compile, saves the window and quits.

Output: out/screens/<scenario>_<camera>[_<HHMM>].png. The time is in the name
only when -Time is given. With -Sequence it saves 5 frames 0.5 s apart as
..._f0.png to ..._f4.png, for checking animation.

Repeatable: Godot runs with --fixed-fps 60, so every frame advances exactly
1/60 s. The sim ticks, the shader TIME and the camera snap are then the same on
every run, and two runs of the same command give the same image.

It needs a real window (not headless), but not focus: the game pins its focus
state to ACTIVE while capturing, so it renders at full rate behind other
windows. The window must fit on the screen at -Size.

Game side: src/app/boot.gd (--scenario, --camera, --time, --warmup-ticks) and
src/debug/shot_capture.gd (--shot*). Extra --name=value arguments go to the
game, for example --pixel-scale=1 for the smooth look.

.EXAMPLE
tools/screenshot.ps1 -Scenario style_frame
Writes out/screens/style_frame_default.png at 1920 x 1080.
.EXAMPLE
tools/screenshot.ps1 -Scenario style_frame -Camera tank -Time 21:00
Writes out/screens/style_frame_tank_2100.png.
.EXAMPLE
tools/screenshot.ps1 -Scenario style_frame -Sequence
Writes out/screens/style_frame_default_f0.png ... _f4.png.
#>
[CmdletBinding()]
param(
    # Scenario name (scenarios/<name>.json) or a path to a .json file.
    [Parameter(Mandatory = $true)][string]$Scenario,
    # Camera preset of the scenario. Default: its default_camera.
    [string]$Camera = '',
    # Time of day HH:MM. Default: the scenario's start time.
    [string]$Time = '',
    # Window size WIDTHxHEIGHT.
    [string]$Size = '1920x1080',
    # Save 5 frames 0.5 s apart instead of one.
    [switch]$Sequence,
    # Sim ticks to run before the shot (10 ticks = 1 real second at 1x).
    [int]$WarmupTicks = 200,
    # Frames to wait after start so shaders compile and the view settles.
    [int]$DelayFrames = 120,
    # Output folder (relative paths are from the repo root). Not "-OutDir":
    # dot-sourcing godot.ps1 sets $outDir, and PowerShell names ignore case.
    [string]$ShotDir = 'out/screens',
    # Seconds before the run is killed.
    [int]$TimeoutSec = 300,
    # Force the import pass even if .godot/ looks up to date.
    [switch]$Import,
    # Extra arguments for the game, placed after `--`.
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$GameArgs = @()
)

$shotFolder = $ShotDir
. (Join-Path $PSScriptRoot 'godot.ps1')

if ($Size -notmatch '^(\d+)x(\d+)$') {
    Write-Host "[screenshot] -Size must look like 1920x1080, got '$Size'"
    exit 2
}
if ($Time -ne '' -and $Time -notmatch '^\d{1,2}:\d{2}$') {
    Write-Host "[screenshot] -Time must look like 17:30, got '$Time'"
    exit 2
}

# Read the scenario for its default camera and start time.
$scenarioFile = $Scenario
if (-not $scenarioFile.EndsWith('.json')) { $scenarioFile = Join-Path $RepoRoot "scenarios\$Scenario.json" }
elseif (-not [System.IO.Path]::IsPathRooted($scenarioFile)) { $scenarioFile = Join-Path $RepoRoot $scenarioFile }
if (-not (Test-Path -LiteralPath $scenarioFile -PathType Leaf)) {
    Write-Host "[screenshot] no scenario file: $scenarioFile"
    exit 2
}
try {
    $scenarioData = Get-Content -LiteralPath $scenarioFile -Raw | ConvertFrom-Json
} catch {
    Write-Host "[screenshot] $scenarioFile is not valid JSON: $($_.Exception.Message)"
    exit 2
}
$scenarioName = [System.IO.Path]::GetFileNameWithoutExtension($scenarioFile)
$props = $scenarioData.PSObject.Properties.Name
$cameraName = $Camera
if ($cameraName -eq '' -and ($props -contains 'default_camera')) { $cameraName = [string]$scenarioData.default_camera }
if ($cameraName -eq '') { $cameraName = 'start' }
$clock = $Time
if ($clock -eq '' -and ($props -contains 'time')) { $clock = [string]$scenarioData.time }

$fileName = "${scenarioName}_${cameraName}"
if ($Time -ne '') { $fileName += '_' + $Time.Replace(':', '').PadLeft(4, '0') }
if (-not [System.IO.Path]::IsPathRooted($shotFolder)) { $shotFolder = Join-Path $RepoRoot $shotFolder }
$shotPath = Join-Path $shotFolder "$fileName.png"

$null = Test-GodotVersion
Update-GodotImport -Force:$Import

$engineArgs = @('--fixed-fps', '60', '--resolution', $Size, '--position', '40,40')
$userArgs = @("--scenario=$Scenario", "--warmup-ticks=$WarmupTicks", "--shot=$shotPath",
    "--shot-delay-frames=$DelayFrames", "--shot-size=$Size", '--quit')
if ($Camera -ne '') { $userArgs += "--camera=$Camera" }
if ($clock -ne '') { $userArgs += "--time=$clock" }
$expected = @($shotPath)
if ($Sequence) {
    $userArgs += @('--shot-sequence=5', '--shot-interval=0.5')
    $stem = $shotPath.Substring(0, $shotPath.Length - 4)
    $expected = @(0..4 | ForEach-Object { "${stem}_f$_.png" })
}
if ($null -ne $GameArgs) { $userArgs += $GameArgs }

# Remove old output first, so a failed run can't pass with yesterday's files.
foreach ($f in $expected) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } }

$runArgs = $engineArgs + @('--') + $userArgs
Write-Host "[screenshot] args: $($runArgs -join ' ')"
$code = Invoke-Godot -Arguments $runArgs -TimeoutSec $TimeoutSec
$missing = @($expected | Where-Object { -not (Test-Path -LiteralPath $_) })
if ($code -eq 0 -and $missing.Count -eq 0) {
    foreach ($f in $expected) { Write-Host "[screenshot] saved $f" }
    exit 0
}
Write-Host "[screenshot] FAILED (exit code $code); missing: $($missing -join ', ')"
if ($code -eq 0) { $code = 1 }
exit $code
