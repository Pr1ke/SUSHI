<#
.SYNOPSIS
Captures a G1 style-lab scene (the farm or the kitchen frame) to a PNG.

.DESCRIPTION
Runs the import pass if needed, opens the scene in a 1920x1080 window, waits for
shaders to settle, saves out/screens/<Name>.png and quits. The generic
scenario screenshot harness is tools/screenshot.ps1 (M0-10); this one only
serves the hand-assembled style frames until M1-16 rebuilds them as scenarios.

Scenes:
  farm     src/debug/style_lab/style_frame.tscn (Frame A, farm exterior)
           cameras: overview, default (ART zoom 22), tank, paddy, shop, coast, rotated
  kitchen  src/debug/style_lab/style_kitchen.tscn (Frame B, restaurant interior)
           cameras: overview, line, dining

Both render as pixel art (ART 4a). -PixelScale sets screen pixels per internal
pixel: 2 = 960x540, 3 = 640x360 (default), 4 = 480x270 at 1080p, 1 = the old
smooth look at full resolution.

.EXAMPLE
tools/style_lab.ps1
Writes out/screens/style_farm_overview.png at pixel scale 3.
.EXAMPLE
tools/style_lab.ps1 -Camera overview -PixelScale 4 -Name g1b_farm_px4
.EXAMPLE
tools/style_lab.ps1 -Scene kitchen -Hour 20
.EXAMPLE
tools/style_lab.ps1 -Interactive
Opens the scene without capturing (keys 1-9 switch presets, [ ] change the hour,
O toggles outlines, P cycles the pixel scale).
#>
[CmdletBinding()]
param(
    [ValidateSet('farm', 'kitchen')]
    [string]$Scene = 'farm',
    [string]$Camera = 'overview',
    # Output file name without extension, under out/screens/. Default: style_<Scene>_<Camera>.
    [string]$Name = '',
    # Folder for the PNG (absolute, or relative to the repo). Default: out/screens.
    [string]$ShotDir = 'out/screens',
    # Game hour, 0-24. 17.5 is golden hour.
    [double]$Hour = 17.5,
    # Orthographic size override (0 = use the preset).
    [double]$Zoom = 0,
    # Screen pixels per internal pixel (1 = smooth, full resolution).
    [ValidateRange(1, 8)]
    [int]$PixelScale = 3,
    [int]$Frames = 90,
    [string]$Size = '1920x1080',
    [switch]$NoOutline,
    [switch]$Interactive
)

. (Join-Path $PSScriptRoot 'godot.ps1')

$null = Test-GodotVersion
Update-GodotImport

$scenePath = 'res://src/debug/style_lab/style_frame.tscn'
if ($Scene -eq 'kitchen') { $scenePath = 'res://src/debug/style_lab/style_kitchen.tscn' }
if ($Name -eq '') { $Name = "style_${Scene}_$Camera" }
$shot = ($ShotDir.TrimEnd('/', '\') + "/$Name.png").Replace('\', '/')
$inv = [System.Globalization.CultureInfo]::InvariantCulture
$userArgs = @("--lab-camera=$Camera", ('--hour=' + $Hour.ToString($inv)), "--pixel-scale=$PixelScale")
if ($Zoom -gt 0) { $userArgs += ('--zoom=' + $Zoom.ToString($inv)) }
if ($NoOutline) { $userArgs += '--no-outline' }
if (-not $Interactive) { $userArgs += @("--shot=$shot", "--frames=$Frames", "--size=$Size") }

$runArgs = @($scenePath, '--') + $userArgs
Write-Host "[style_lab] $($runArgs -join ' ')"
$code = Invoke-Godot -Arguments $runArgs -TimeoutSec 180
if (-not $Interactive) {
    $full = $shot
    if (-not [System.IO.Path]::IsPathRooted($shot)) { $full = Join-Path $RepoRoot $shot }
    if ($code -eq 0 -and (Test-Path -LiteralPath $full)) {
        Write-Host "[style_lab] wrote $full"
    } else {
        Write-Warning "[style_lab] capture failed (exit $code)."
    }
}
exit $code
