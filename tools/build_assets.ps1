<#
.SYNOPSIS
Rebuilds the palette atlas and every scripted 3D model with Blender (ART section 10.1).

.DESCRIPTION
1. Runs asset_src/blender/gen_palette.py -> assets/textures/palette.png and palette.json.
2. Runs every asset script under asset_src/blender/ (any *.py except the shared
   modules lowpoly_kit.py, palette_def.py, gen_palette.py, meshy_cleanup.py and files starting with
   an underscore) -> assets/models/*.glb. Each script prints one line per model
   with its triangle count against the ART section 5 budget.
3. Fails (non-zero exit) if any script errors or a model is over budget.

-Only filters by script name or model name (substring match), for example
-Only salmon, -Only pipes, -Only nature_rock_a. The palette is always rebuilt
unless -SkipPalette is given.

Blender's own Python runs the scripts. Never use the system `python` here.

.EXAMPLE
tools/build_assets.ps1
.EXAMPLE
tools/build_assets.ps1 -Only tank
#>
[CmdletBinding()]
param(
    # Only build scripts or models whose name contains this text.
    [string]$Only = '',
    [switch]$SkipPalette,
    # Kill a single Blender run after this many seconds.
    [int]$TimeoutSec = 300
)

. (Join-Path $PSScriptRoot 'blender.ps1')

$srcDir = Join-Path $RepoRoot 'asset_src\blender'
$modelsDir = Join-Path $RepoRoot 'assets\models'
$texDir = Join-Path $RepoRoot 'assets\textures'
$shared = @('lowpoly_kit.py', 'palette_def.py', 'gen_palette.py', 'meshy_cleanup.py')

$failed = @()
if (-not $SkipPalette) {
    Write-Host '[build_assets] palette'
    $code = Invoke-Blender -TimeoutSec $TimeoutSec -Arguments @(
        '--background', '--factory-startup', '--python-exit-code', '1',
        '--python', (Join-Path $srcDir 'gen_palette.py'), '--', '--out-dir', $texDir)
    if ($code -ne 0) { $failed += 'gen_palette.py' }
}

$scripts = Get-ChildItem -LiteralPath $srcDir -Recurse -Filter '*.py' |
    Where-Object { ($shared -notcontains $_.Name) -and (-not $_.Name.StartsWith('_')) -and ($_.FullName -notmatch '__pycache__') } |
    Sort-Object FullName

$ran = 0
foreach ($s in $scripts) {
    $scriptArgs = @('--out-dir', $modelsDir)
    if ($Only -ne '') {
        # A script matches by its own name; otherwise pass -Only through so it
        # builds only the matching models (it may build none).
        if ($s.BaseName -notlike "*$Only*") { $scriptArgs += @('--only', $Only) }
    }
    $rel = $s.FullName.Substring($RepoRoot.Length + 1)
    Write-Host "[build_assets] $rel"
    $code = Invoke-Blender -TimeoutSec $TimeoutSec -Arguments (@(
        '--background', '--factory-startup', '--python-exit-code', '1',
        '--python', $s.FullName, '--') + $scriptArgs)
    $ran++
    if ($code -ne 0) {
        Write-Warning "[build_assets] $rel failed with exit code $code"
        $failed += $rel
    }
}

if ($failed.Count -gt 0) {
    Write-Host ("[build_assets] FAILED: " + ($failed -join ', '))
    exit 1
}
Write-Host "[build_assets] done: $ran script(s)."
exit 0
