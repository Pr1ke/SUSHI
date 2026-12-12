# P00 · infra · Make tools/*.ps1 run on Linux (pwsh 7) as well as Windows (PowerShell 5.1)
Branch: `infra/linux-tools` · Card: none (infrastructure) · Size: S–M

## Goal
On this Linux machine (CachyOS) these all work:
- `pwsh -NoProfile -File tools/test.ps1`
- `tools/lint.ps1`, `tools/run.ps1`, `tools/screenshot.ps1`, `tools/balance.ps1` and `tools/bench.ps1`
- `tools/build_assets.ps1`, which needs Blender

Windows PowerShell 5.1 must keep working exactly as before. The result is a green baseline: every test that passed on Windows passes on Linux, or is listed in the report with the reason.

## Prerequisites (the user does these before the packet starts)
- `git lfs install && git lfs pull`. All 89 `.glb`, `.png`, `.ogg` and `.wav` files are LFS pointers until then.
- A Godot 4.7.2 **standard** Linux build (`Godot_v4.7.2-stable_linux.x86_64`) and pwsh 7.
- `tools/paths.local.ps1` (git-ignored) with:
  ```powershell
  $env:GODOT_BIN = '/full/path/to/Godot_v4.7.2-stable_linux.x86_64'
  $env:BLENDER_BIN = '/full/path/to/blender'   # optional, only for build_assets
  ```

## Read (only these)
- `tools/common.ps1`: the whole file. Read the header rules first.
- `tools/godot.ps1`, `tools/blender.ps1`, `tools/test.ps1` and `tools/lint.ps1`: whole files.
- `tools/run.ps1`, `screenshot.ps1`, `balance.ps1`, `bench.ps1` and `build_assets.ps1`: skim them for paths and process calls.
- Find the Windows-isms you need to fix with:
  `grep -n -E "\\\\|\.exe|taskkill|LOCALAPPDATA|ProgramFiles|APPDATA|USERPROFILE|TEMP" tools/*.ps1`

## Decisions already made
1. **One set of scripts.** Keep them PowerShell and make them cross-platform. No bash copies.
2. **Stay compatible with PowerShell 5.1:**
   - no `??`, `?:` or `&&`
   - ASCII only
   - `$IsWindows` doesn't exist in 5.1. Add this to `common.ps1` and use it everywhere:
     ```powershell
     function Test-IsWindows { return ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT) }
     ```
3. **Path literals use forward slashes** (`'out/logs'`, `'.godot/project_sushi_import.stamp'`). Windows and .NET accept `/`. Where code trims or splits on `'\'`, handle both separators, e.g. `TrimEnd('\', '/')`.
4. **Known install paths**, used only when the env var is unset:
   - Windows: unchanged (winget Godot `_console.exe`, `Program Files` Blender).
   - Linux: the first that exists of `godot` on `PATH` (`Get-Command godot -ErrorAction SilentlyContinue`), then `/usr/bin/godot` and `/usr/local/bin/godot`. Do the same for `blender`.
   - Never call `Join-Path` on a null env var. `$env:LOCALAPPDATA` and `$env:ProgramFiles` are null on Linux, and StrictMode makes that throw.
5. **The `_console.exe` swap** in `godot.ps1` (and its reverse in `bg_probe.ps1`) runs only on Windows.
6. **Killing a process tree:**
   - Windows: keep `taskkill.exe /T /F`.
   - Elsewhere: `$proc.Kill($true)`. That's .NET Core, which is fine, because non-Windows means pwsh 7.
   - Put this in one helper in `common.ps1`, `Stop-ProcessTree -Process $proc`, and use it everywhere.
7. **`bg_probe.ps1` stays Windows-only.** It measures Windows focus behavior (TECH §6.1). At its top, `throw` this message when not on Windows: `bg_probe.ps1 measures Windows focus states (TECH 6.1); it only runs on Windows.`
8. **Don't change any `.gd` file, `project.godot` or any test**, unless a test fails only because of a Windows path assumption in GDScript. In that case, fix the path handling and list it in the report.
9. **CLAUDE.md:** in the "Commands" section, replace the bullet that starts with `- **Calling them.**` with:
   ```
   - **Calling them.** In a PowerShell session, run `tools/test.ps1`. From Git Bash, or any shell where script execution is disabled (the Windows default), run `powershell -NoProfile -ExecutionPolicy Bypass -File tools/test.ps1`. On Linux, run `pwsh -NoProfile -File tools/test.ps1` (pwsh 7; set `GODOT_BIN` to the `Godot_v4.7.2-stable_linux.x86_64` binary in `tools/paths.local.ps1`).
   ```
   Make no other doc edits.

## Build
- `tools/common.ps1`:
  - add `Test-IsWindows` and `Stop-ProcessTree`
  - make `Resolve-ToolExe` accept an empty `-KnownPath`, plus an optional `-PathCommand` name to look up on `PATH`
  - fix the separator handling
- `tools/godot.ps1` and `tools/blender.ps1`: per-OS known paths, and the console-exe swap on Windows only.
- Every other `tools/*.ps1`: forward-slash literals, and `Stop-ProcessTree` instead of `taskkill`.
- `tools/bg_probe.ps1`: the Windows-only guard.

## Tests to write first
None. This is script work. The test suite is the check.

## Don't touch
`src/`, `tests/`, `data/` and `docs/` (except the CLAUDE.md bullet above). Godot settings.

## Done when
- [ ] `pwsh -NoProfile -File tools/test.ps1` on Linux runs the import pass and then the whole suite. Paste the totals line in the report. List every failing test with its first error line, and say whether it's platform-related.
- [ ] `pwsh -NoProfile -File tools/lint.ps1` runs and leaves no `override.cfg` behind. It reports zero problems, or the report lists them.
- [ ] `pwsh -NoProfile -File tools/run.ps1 -Scenario shack -QuitAfter 300` opens a window and exits 0.
- [ ] `pwsh -NoProfile -File tools/screenshot.ps1 -Scenario style_frame` writes a PNG under `out/screens/`. Give its path in the report; the orchestrator will look at it.
- [ ] `grep -n "taskkill" tools/*.ps1` shows only the Windows branch of `Stop-ProcessTree`, and `bg_probe.ps1` if it keeps its own Windows-only code.
- [ ] Every changed script is still ASCII-only: `grep -P '[^\x00-\x7F]' tools/*.ps1` prints nothing.
