# ProjectSushi: guide for agents

Working title **Reel to Roll** (placeholder, see `docs/OPEN_QUESTIONS.md`).

A cozy isometric automation game. The player runs fish farms and crop fields on a seaside island, plus the sushi restaurants they supply. Anything the player sets up keeps running without input, so the game can sit in a corner of the screen while they watch a movie. They can drop back in at any time to plan, build and tune.

Every agent session loads this file. Read all of it, then read the docs your task card points to.

## Read order
1. `docs/DECISIONS.md`: locked decisions. Don't reopen them. If you think one is wrong, write it up in `docs/OPEN_QUESTIONS.md`.
2. `docs/ROADMAP.md`: milestones, workstreams, gates, and what can run in parallel.
3. Your task card in `docs/tasks/`: scope, dependencies, acceptance criteria.
4. The sections your card references:
   - `docs/GDD.md`: game design (what and why)
   - `docs/CONTENT.md`: content tables and starting numbers
   - `docs/TECH.md`: architecture and engine rules (how)
   - `docs/ART_AUDIO.md`: look, sound, asset pipeline

## Rules you must not break
- **Keep the simulation and the view apart.** Code under `src/core/` and `src/sim/` never touches Nodes, the scene tree, `Time`, `OS`, `Input`, or the global random functions. It is plain data, advanced on a fixed tick. Views read sim state. UI changes the sim only by issuing Commands. (TECH §2–3)
- **Determinism.** The same seed plus the same command log must produce the same state hash. Use `world.rng(&"stream")`, never `randf()` or `randi()`.
- **Background first.** Nothing may need player input to keep running. No "click to collect". Every failure is gradual, shows up as an alert, and can be recovered from. (GDD §4, §14)
- **Content lives in data.** Species, crops, recipes, buildings, dishes, customers, decor and research go in `data/*.json`. Don't hard-code content numbers in systems.
- **Typed GDScript.** Use static types everywhere. Untyped declarations are configured as errors.
- **Licensed assets only.** Everything in `assets/` must be made by us or be CC0, OFL or explicitly licensed, and logged in `assets/LICENSES.md`.
- **Don't recreate existing games.** Stardew Valley and Factorio are references for feel only. Don't copy their characters, art, UI layouts, names or music.

## Commands (PowerShell, from the repo root)
These scripts are created during M0 (`docs/tasks/M0_foundation.md`). The last column says which task adds each one.

| What | Command | Added in |
|---|---|---|
| Run the game | `tools/run.ps1 [-Scenario <name>] [-QuitAfter <frames>]` (extra args pass through, e.g. `--camera=<preset> --time=HH:MM`) | M0-01 |
| Quick screenshot of the running game | `tools/run.ps1 -Shot out/screens/x.png [-ShotDelayFrames N]` (needs a real window, not headless) | M0-06 |
| Unit and integration tests (headless) | `tools/test.ps1 [-Filter <script>] [-Test <test>]` | M0-01 |
| Screenshot of a scenario | `tools/screenshot.ps1 -Scenario <name> [-Camera <preset>] [-Time 17:30] [-Sequence]` → `out/screens/*.png` | M0-10 |
| Balance run (headless, fast) | `tools/balance.ps1 -Scenario <name> -Days <n>` → `out/balance/*.md` and `*.csv` | M0-08 |
| Benchmark (windowed, real time) | `tools/bench.ps1 -Scenario <name> [-Seconds 10] [-Speed 1] [-Headless]` → `out/bench/<scenario>.md` | M0-11 |
| Warnings lint (every warning is an error) | `tools/lint.ps1` → `out/logs/lint.log` | M0-11 |
| Rebuild 3D assets (needs Blender) | `tools/build_assets.ps1 [-Only <name>]` | M0-09 |

- **Calling them.** In a PowerShell session, run `tools/test.ps1`. From Git Bash, or any shell where script execution is disabled (the Windows default), run `powershell -NoProfile -ExecutionPolicy Bypass -File tools/test.ps1`.
- **Executables.** The scripts find them on their own. The order is the process env var, then the user-level env var (agent shells often don't inherit it), then the known install path. Per-machine overrides go in `tools/paths.local.ps1` (git-ignored), for example `$env:GODOT_BIN = '...'`.
  - `GODOT_BIN`: Godot 4.7.2, `%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe`. Always use the `_console.exe`. The other exe sends no output to the terminal.
  - `BLENDER_BIN`: Blender 5.3, `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`.
- **Import pass.** `run.ps1` and `test.ps1` first run `godot --headless --import` whenever `.godot/` is missing or any project file changed since the last import. Fresh worktrees need this for `class_name` lookups. It takes about 5 to 10 s. Force it with `-Import`.
- **`test.ps1`.** Runs every `test_*.gd` under `tests/`, recursively. Exit code 0 means pass. `-Filter` matches test script file names, and `-Test` matches test function names. The run also fails when any script fails to parse (GUT by itself only warns about that) and when no tests ran. The full log is in `out/logs/test.log`.
- **`run.ps1`.** It blocks until the window closes, so agents should pass `-QuitAfter 300` (frames). In debug builds the window title reads "Reel to Roll (DEBUG)", because the engine adds the suffix.
- **Warnings.** Untyped declarations are errors, so they show up in the test run. Headless runs (tests included) don't print `unsafe_*` and the other warnings, so `tools/lint.ps1` checks them: it writes a temporary, git-ignored `override.cfg` that raises every GDScript warning to an error (except `return_value_discarded`, which the project turns off), compiles every `.gd` under `src/` and `tests/`, lists each problem as `path:line: message`, and removes the override again. Silence a warning on purpose with `@warning_ignore("<name>")` on the statement.
- **New tool scripts.** Dot-source `tools/godot.ps1` (it gives you `$GodotBin`, `Update-GodotImport` and `Invoke-Godot`) or `tools/blender.ps1` (`$BlenderBin`, `Invoke-Blender`). Keep them compatible with PowerShell 5.1 and ASCII-only (see the header of `tools/common.ps1`).

## Workflow for each task
1. Take one task card. Set `Status: in-progress` and fill in your branch name on the card.
2. Create the branch `task/<ID>-<slug>`, for example `task/M1-03-crops-core`.
3. For sim work, write the tests first, in `tests/sim/` or `tests/integration/`. For view work, add or update a screenshot scenario, then **open the PNG and look at it** before you call the task done.
4. A task is done when:
   - its acceptance criteria are met
   - `tools/test.ps1` passes
   - `tools/lint.ps1` passes, so there are no new warnings
   - for visual tasks, you have checked a screenshot against `docs/ART_AUDIO.md`
   - the card is updated: `Status: review`, plus a few lines under "Notes for next agent"
5. If you find a gap in the design:
   - For a small gap, decide, implement, and record the choice in your card's notes.
   - If the gap touches a pillar, the shape of the economy, or a locked decision, add it to `docs/OPEN_QUESTIONS.md` and don't build that part.
6. Tasks marked **GATE** need the user's sign-off. Stop and ask. Never approve one yourself.
7. Don't edit other tasks' cards, except to add a "Blocked by" note.

## Code conventions
- File names in `snake_case.gd`, one `class_name` per file, about 400 lines at most. Split anything longer.
- Sim state classes `extends RefCounted` and implement `to_dict()` and `static func from_dict()`.
- Sim systems `extends SimSystem` and implement `tick()` and `fast_forward()` (TECH §3).
- Use signals only in view and UI code. The sim reports outward through `world.events`.
- Every public class and function gets a `##` doc comment.
- Commit messages look like `M1-03: rice paddy growth stages`. Keep commits small and focused.
