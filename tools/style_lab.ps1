<#
.SYNOPSIS
Captures the M0-09 style frame showcase scene (src/debug/style_lab/style_frame.tscn) to a PNG.

.DESCRIPTION
Runs the import pass if needed, opens the scene in a 1920x1080 window, waits for
shaders to settle, saves out/screens/<Name>.png and quits. The generic
scenario screenshot harness is tools/screenshot.ps1 (M0-10); this one only
serves the hand-assembled style frame until M1-16 rebuilds it as a scenario.

Camera presets: overview (the G1 frame), default (ART zoom 22), tank,
interior, paddy, coast, rotated.

.EXAMPLE
tools/style_lab.ps1
Writes out/screens/style_frame_overview.png.
.EXAMPLE
tools/style_lab.ps1 -Camera tank -Name style_frame_tank
.EXAMPLE
tools/style_lab.ps1 -Interactive
Opens the scene without capturing (keys 1-7 switch presets, [ ] change the hour, T and O toggle tilt-shift and outlines).
#>
[CmdletBinding()]
param(
    [string]$Camera = 'overview',
    # Output file name without extension, under out/screens/. Default: style_frame_<Camera>.
    [string]$Name = '',
    # Game hour, 0-24. 17.5 is golden hour.
    [double]$Hour = 17.5,
    # Orthographic size override (0 = use the preset).
    [double]$Zoom = 0,
    [int]$Frames = 90,
    [string]$Size = '1920x1080',
    [switch]$NoDof,
    [switch]$NoOutline,
    [switch]$Interactive
)

. (Join-Path $PSScriptRoot 'godot.ps1')

$null = Test-GodotVersion
Update-GodotImport

if ($Name -eq '') { $Name = "style_frame_$Camera" }
$shot = "out/screens/$Name.png"
$hourText = $Hour.ToString([System.Globalization.CultureInfo]::InvariantCulture)
$userArgs = @("--camera=$Camera", "--hour=$hourText")
if ($Zoom -gt 0) { $userArgs += ('--zoom=' + $Zoom.ToString([System.Globalization.CultureInfo]::InvariantCulture)) }
if ($NoDof) { $userArgs += '--no-dof' }
if ($NoOutline) { $userArgs += '--no-outline' }
if (-not $Interactive) { $userArgs += @("--shot=$shot", "--frames=$Frames", "--size=$Size") }

$runArgs = @('res://src/debug/style_lab/style_frame.tscn', '--') + $userArgs
Write-Host "[style_lab] $($runArgs -join ' ')"
$code = Invoke-Godot -Arguments $runArgs -TimeoutSec 180
if (-not $Interactive) {
    $full = Join-Path $RepoRoot $shot
    if ($code -eq 0 -and (Test-Path -LiteralPath $full)) {
        Write-Host "[style_lab] wrote $full"
    } else {
        Write-Warning "[style_lab] capture failed (exit $code)."
    }
}
exit $code
