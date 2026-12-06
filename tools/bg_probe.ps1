<#
.SYNOPSIS
Background runtime probe (M0-07, TECH section 6): runs the game in one focus state,
samples its CPU and GPU use, and writes a report to out/bg_probe/.

.DESCRIPTION
Starts the game window (the GUI exe, so the PID is the game itself) with
`-- --bg-probe=<Seconds> --bg-mode=<Mode>`; the game side is src/debug/bg_probe.gd.
While it runs, this script samples the game process every SampleSec seconds:
- CPU: Get-Process TotalProcessorTime deltas, as % of one logical CPU and as %
  of all logical CPUs.
- GPU: the per-process "GPU Engine" counters through WMI (what Task Manager
  shows), plus whole-GPU utilization from nvidia-smi when it is installed.
Only the samples between the game's `MEASURE start` and `RESULT` lines count.

Modes:
- active     The game pins its ACTIVE state (baseline). Leave the window alone.
- unfocused  After the warm-up this script starts a small focus-holder window (its own
             process, beside the game) that takes focus. The game must log
             the focus loss. At the end the holder closes and focus goes back.
- covered    As unfocused, but the window covers the game window completely.
- minimized  The game minimizes itself, and restores itself at the end.
- forced-unfocused  The game pins its UNFOCUSED policy (20 fps) with no real focus
             change. For a locked screen, where no window can take focus.

Outputs in out/bg_probe/: <stamp>_<mode>.log (game log), .csv (samples), .md (summary).
Exit code: the game's (0 = drift within 1%), or 124 on timeout (the game is killed).

.EXAMPLE
tools/bg_probe.ps1 -Mode minimized -Seconds 600
.EXAMPLE
tools/bg_probe.ps1 -Mode unfocused -Seconds 60 -GameArgs '--sim-speed=4'
#>
[CmdletBinding()]
param(
    # Focus state to measure.
    [ValidateSet('active', 'unfocused', 'covered', 'minimized', 'forced-unfocused')][string]$Mode = 'minimized',
    # Wall-clock seconds to measure (the game adds a few seconds of warm-up and restore).
    [int]$Seconds = 600,
    # Seconds between CPU/GPU samples.
    [double]$SampleSec = 2,
    # Extra game arguments, for example '--sim-speed=4'.
    [string[]]$GameArgs = @()
)

. (Join-Path $PSScriptRoot 'godot.ps1')
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class BgProbeWin {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool attach);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    public static uint ForegroundPid() {
        uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid); return pid;
    }
    // SetForegroundWindow, and if Windows' foreground lock refuses it, again while
    // attached to the input queue of the current foreground window.
    public static string Force(IntPtr h) {
        if (SetForegroundWindow(h) && GetForegroundWindow() == h) return "direct";
        uint ignored;
        uint fgThread = GetWindowThreadProcessId(GetForegroundWindow(), out ignored);
        uint me = GetCurrentThreadId();
        bool attached = fgThread != 0 && fgThread != me && AttachThreadInput(me, fgThread, true);
        BringWindowToTop(h);
        SetForegroundWindow(h);
        if (attached) AttachThreadInput(me, fgThread, false);
        return GetForegroundWindow() == h ? "attached" : "refused";
    }
}
'@

$guiExe = $GodotBin -replace '_console\.exe$', '.exe'
if (-not (Test-Path -LiteralPath $guiExe -PathType Leaf)) { $guiExe = $GodotBin }
Update-GodotImport

$outDir = Join-Path $RepoRoot 'out\bg_probe'
if (-not (Test-Path -LiteralPath $outDir)) { New-Item -ItemType Directory -Path $outDir | Out-Null }
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$base = Join-Path $outDir "${stamp}_$Mode"
$logFile = "$base.log"
$csvFile = "$base.csv"
$mdFile = "$base.md"
$logicalCpus = [Environment]::ProcessorCount
$hasNvidiaSmi = $null -ne (Get-Command nvidia-smi -ErrorAction SilentlyContinue)
$inv = [System.Globalization.CultureInfo]::InvariantCulture
# Report numbers with a decimal point whatever the Windows locale.
[System.Threading.Thread]::CurrentThread.CurrentCulture = $inv

function Get-UnixNow { return [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 1000.0 }

function Get-GpuSample([int]$ProcessId) {
    # WQL LIKE treats _ as a wildcard; [_] matches a literal underscore.
    $filter = "Name LIKE 'pid[_]$ProcessId[_]%'"
    $engines = @(Get-CimInstance -ClassName Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -Filter $filter -ErrorAction SilentlyContinue)
    $sum3d = 0.0; $max = 0.0
    foreach ($e in $engines) {
        $u = [double]$e.UtilizationPercentage
        if ($e.Name -like '*engtype_3D') { $sum3d += $u }
        if ($u -gt $max) { $max = $u }
    }
    $total = -1.0
    if ($hasNvidiaSmi) {
        $line = & nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits | Select-Object -First 1
        $parsed = 0.0
        if ([double]::TryParse(([string]$line).Trim(), [System.Globalization.NumberStyles]::Float, $inv, [ref]$parsed)) { $total = $parsed }
    }
    return @{ Gpu3d = $sum3d; GpuMax = $max; GpuTotal = $total }
}

# The focus holder runs as its own new process: Windows' foreground lock refuses
# SetForegroundWindow from this script (it is not the foreground process), but
# lets a newly started process activate its first window, as it does for the game.
$HolderScript = @'
param([int]$X, [int]$Y, [int]$W, [int]$H, [int]$Borderless, [string]$StopFile, [string]$StatusFile, [int]$MaxSec)
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class HolderWin { [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow(); }'
$form = New-Object System.Windows.Forms.Form
$form.Text = 'Reel to Roll background probe'
$form.StartPosition = 'Manual'
$form.TopMost = $true
$form.BackColor = [System.Drawing.Color]::FromArgb(40, 44, 52)
if ($Borderless -ne 0) { $form.FormBorderStyle = 'None' }
$form.Bounds = New-Object System.Drawing.Rectangle($X, $Y, $W, $H)
$label = New-Object System.Windows.Forms.Label
$label.Dock = 'Fill'
$label.ForeColor = [System.Drawing.Color]::White
$label.TextAlign = 'MiddleCenter'
$label.Text = 'Background probe: this window holds focus and closes by itself.'
$form.Controls.Add($label)
$started = [DateTime]::UtcNow
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 200
$timer.Add_Tick({
    if ((Test-Path -LiteralPath $StopFile) -or ([DateTime]::UtcNow - $started).TotalSeconds -gt $MaxSec) { $form.Close() }
})
$form.Add_Shown({
    $form.Activate()
    $null = [HolderWin]::SetForegroundWindow($form.Handle)
    $ok = [HolderWin]::GetForegroundWindow() -eq $form.Handle
    Set-Content -LiteralPath $StatusFile -Value ("shown foreground=" + $ok) -Encoding Ascii
    $timer.Start()
})
[System.Windows.Forms.Application]::Run($form)
'@

function Start-FocusHolder([IntPtr]$GameHwnd, [bool]$Cover) {
    if ($Cover) {
        $r = New-Object BgProbeWin+RECT
        $null = [BgProbeWin]::GetWindowRect($GameHwnd, [ref]$r)
        $margin = 60
        $bounds = @(($r.Left - $margin), ($r.Top - $margin), ($r.Right - $r.Left + 2 * $margin), ($r.Bottom - $r.Top + 2 * $margin))
    } else {
        $area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $bounds = @(($area.Right - 440), ($area.Bottom - 160), 420, 140)
    }
    $scriptFile = "$base.holder.ps1"
    Set-Content -LiteralPath $scriptFile -Value $HolderScript -Encoding Ascii
    $holderArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', $scriptFile,
        '-X', $bounds[0], '-Y', $bounds[1], '-W', $bounds[2], '-H', $bounds[3], '-Borderless', [int]$Cover,
        '-StopFile', "$base.stop", '-StatusFile', "$base.holder.txt", '-MaxSec', ($Seconds + 300))
    $p = Start-Process -FilePath 'powershell.exe' -ArgumentList (ConvertTo-ArgumentString -Arguments $holderArgs) -PassThru
    $null = $p.Handle
    for ($i = 0; $i -lt 100 -and -not (Test-Path -LiteralPath "$base.holder.txt"); $i++) { Start-Sleep -Milliseconds 100 }
    $status = if (Test-Path -LiteralPath "$base.holder.txt") { (Get-Content -LiteralPath "$base.holder.txt" -Raw).Trim() } else { 'no status' }
    Write-Host "[bg_probe] focus holder pid $($p.Id) ($(if ($Cover) { 'covering the game' } else { 'beside the game' })): $status"
    return $p
}

function Stop-FocusHolder($Holder) {
    if ($null -eq $Holder) { return }
    Set-Content -LiteralPath "$base.stop" -Value 'stop' -Encoding Ascii
    if (-not $Holder.WaitForExit(5000)) { & taskkill.exe /T /F /PID $Holder.Id | Out-Null }
}

$gameArgList = @('--path', $RepoRoot, '--log-file', $logFile, '--', "--bg-probe=$Seconds", "--bg-mode=$Mode") + $GameArgs
Write-Host "[bg_probe] $guiExe $($gameArgList -join ' ')"
$game = Start-Process -FilePath $guiExe -ArgumentList (ConvertTo-ArgumentString -Arguments $gameArgList) -PassThru
$null = $game.Handle
$gamePid = $game.Id
Write-Host "[bg_probe] game pid $gamePid; log $logFile"

$deadline = (Get-UnixNow) + $Seconds + 240
$samples = New-Object System.Collections.Generic.List[object]
$markers = @{}
$events = New-Object System.Collections.Generic.List[string]
$holder = $null
$logPos = 0L
$nextSample = Get-UnixNow
$timedOut = $false
$gameHwnd = [IntPtr]::Zero

function Read-NewLogLines {
    if (-not (Test-Path -LiteralPath $logFile)) { return @() }
    $fs = [System.IO.File]::Open($logFile, 'Open', 'Read', 'ReadWrite')
    try {
        if ($fs.Length -le $script:logPos) { return @() }
        $null = $fs.Seek($script:logPos, 'Begin')
        $buf = New-Object byte[] ($fs.Length - $script:logPos)
        $n = $fs.Read($buf, 0, $buf.Length)
        $text = [System.Text.Encoding]::UTF8.GetString($buf, 0, $n)
        $cut = $text.LastIndexOf("`n")
        if ($cut -lt 0) { return @() }
        $script:logPos += [System.Text.Encoding]::UTF8.GetByteCount($text.Substring(0, $cut + 1))
        return $text.Substring(0, $cut).Split("`n") | ForEach-Object { $_.TrimEnd("`r") }
    } finally {
        $fs.Dispose()
    }
}

function Get-UnixStamp([string]$Line) {
    $m = [regex]::Match($Line, 'unix=([0-9.]+)')
    if (-not $m.Success) { return $null }
    return [double]::Parse($m.Groups[1].Value, $inv)
}

while (-not $game.HasExited) {
    foreach ($line in (Read-NewLogLines)) {
        if ($line -match '^\[(bg-probe|focus)\]') {
            Write-Host "[game] $line"
            $events.Add($line)
        }
        if ($line -match '^\[bg-probe\] waiting for state' -and ($Mode -eq 'unfocused' -or $Mode -eq 'covered')) {
            $game.Refresh()
            $gameHwnd = $game.MainWindowHandle
            Write-Host "[bg_probe] foreground before the holder: pid $([BgProbeWin]::ForegroundPid()) (game $gamePid)"
            $holder = Start-FocusHolder -GameHwnd $gameHwnd -Cover ($Mode -eq 'covered')
        } elseif ($line -match '^\[bg-probe\] MEASURE start') {
            $markers['start'] = Get-UnixStamp $line
        } elseif ($line -match '^\[bg-probe\] RESULT') {
            $markers['end'] = Get-UnixStamp $line
            $markers['result'] = $line
        } elseif ($line -match '^\[bg-probe\] RESTORE requested') {
            Stop-FocusHolder $holder; $holder = $null
            $game.Refresh()
            $gameHwnd = $game.MainWindowHandle
            Write-Host "[bg_probe] handing focus back to the game: $([BgProbeWin]::Force($gameHwnd))"
        } elseif ($line -match '^\[bg-probe\] RESTORE ') {
            $markers['restore'] = $line
        }
    }
    $now = Get-UnixNow
    if ($now -ge $nextSample) {
        $game.Refresh()
        if (-not $game.HasExited) {
            $gpu = Get-GpuSample -ProcessId $gamePid
            $samples.Add([pscustomobject]@{
                unix = $now; cpu_sec = $game.TotalProcessorTime.TotalSeconds
                gpu_3d = $gpu.Gpu3d; gpu_max = $gpu.GpuMax; gpu_total = $gpu.GpuTotal
                fg_pid = [BgProbeWin]::ForegroundPid()
            })
        }
        $nextSample += $SampleSec
    }
    if ($now -gt $deadline) {
        Write-Warning "Timed out; killing the game (pid $gamePid)."
        & taskkill.exe /T /F /PID $gamePid | Out-Null
        $timedOut = $true
        break
    }
    Start-Sleep -Milliseconds 50
}
$null = $game.WaitForExit(10000)
foreach ($line in (Read-NewLogLines)) {
    if ($line -match '^\[(bg-probe|focus)\]') { Write-Host "[game] $line"; $events.Add($line) }
    if ($line -match '^\[bg-probe\] RESTORE ' -and $line -notmatch 'requested') { $markers['restore'] = $line }
}
Stop-FocusHolder $holder
$code = if ($timedOut) { 124 } else { [int]$game.ExitCode }

$samples | Export-Csv -LiteralPath $csvFile -NoTypeInformation

# CPU seconds at time t, interpolated between samples.
function Get-CpuAt([double]$t) {
    for ($i = 1; $i -lt $samples.Count; $i++) {
        $a = $samples[$i - 1]; $b = $samples[$i]
        if ($b.unix -ge $t) {
            if ($b.unix -le $a.unix) { return $b.cpu_sec }
            $f = [Math]::Max(0.0, [Math]::Min(1.0, ($t - $a.unix) / ($b.unix - $a.unix)))
            return $a.cpu_sec + $f * ($b.cpu_sec - $a.cpu_sec)
        }
    }
    return $samples[$samples.Count - 1].cpu_sec
}

$summary = @()
if ($markers.ContainsKey('start') -and $markers.ContainsKey('end') -and $samples.Count -ge 2) {
    $t0 = [double]$markers['start']; $t1 = [double]$markers['end']
    $wall = $t1 - $t0
    $cpuOne = 100.0 * ((Get-CpuAt $t1) - (Get-CpuAt $t0)) / $wall
    $cpuAll = $cpuOne / $logicalCpus
    $inWindow = @($samples | Where-Object { $_.unix -ge $t0 -and $_.unix -le $t1 })
    $gpu3d = ($inWindow | Measure-Object -Property gpu_3d -Average -Maximum)
    $gpuTotal = ($inWindow | Where-Object { $_.gpu_total -ge 0 } | Measure-Object -Property gpu_total -Average)
    $fgOther = @($inWindow | Where-Object { $_.fg_pid -ne $gamePid }).Count
    $summary += ('| Mode | {0} |' -f $Mode)
    $summary += ('| Measured wall time | {0:N1} s ({1} samples) |' -f $wall, $inWindow.Count)
    $summary += ('| CPU, % of one logical CPU | {0:N2} % |' -f $cpuOne)
    $summary += ('| CPU, % of all {0} logical CPUs | {1:N2} % |' -f $logicalCpus, $cpuAll)
    $summary += ('| GPU 3D engine (this process), avg / max | {0:N1} % / {1:N1} % |' -f $gpu3d.Average, $gpu3d.Maximum)
    if ($gpuTotal.Count -gt 0) { $summary += ('| Whole GPU (nvidia-smi, all apps), avg | {0:N1} % |' -f $gpuTotal.Average) }
    $summary += ('| Samples with another app in the foreground | {0} of {1} |' -f $fgOther, $inWindow.Count)
} else {
    $summary += '| Result | no complete measurement window in the log |'
}

$md = @()
$md += "# Background probe: $Mode ($stamp)"
$md += ''
$md += "Game pid $gamePid, exit code $code. Machine: $logicalCpus logical CPUs."
$md += ''
$md += '| Measure | Value |'
$md += '|---|---|'
$md += $summary
$md += ''
$md += '## Game log (probe and focus lines)'
$md += '```'
$md += $events
$md += '```'
Set-Content -LiteralPath $mdFile -Value $md -Encoding Ascii
Write-Host ''
$summary | ForEach-Object { Write-Host $_ }
Write-Host "[bg_probe] report: $mdFile"
Write-Host "[bg_probe] exit code $code"
exit $code
