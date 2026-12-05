# M0: Foundation

Goal: an empty but solid project. Agents can build, test, screenshot and benchmark it, and the visual style is proven and approved.

Card format: **Status** is one of todo, in-progress, review or done. **Branch** is the agent's working branch.

---

### M0-01 · Repo, Godot project and tooling
Status: todo · Branch: — · Workstream: CORE · Depends on: —
Read: TECH §1, §12 · CLAUDE.md

Build:
- `git init`. Add `.gitignore` (Godot's `.godot/`, `out/`, `*.import` caches as appropriate) and `.gitattributes` (LFS for glb, png, ogg, wav).
- A Godot project on the latest stable 4.x. Record the exact version in `project.godot` and TECH §1.
- Project settings: the Forward+ renderer, the window defaults, and the GDScript warning levels from TECH §1.
- The folder skeleton from TECH §12, with `.gitkeep` files.
- Install GUT into `addons/gut/`.
- Tool scripts:
  - `tools/godot.ps1`: resolves `GODOT_BIN` and gives a clear error if it's missing.
  - `tools/run.ps1`.
  - `tools/test.ps1`: headless GUT, exit code propagated, `-Filter` supported.
- `assets/LICENSES.md` (start with the GUT entry) and an empty `README.md` that points to `CLAUDE.md`.
- Tools are already installed (by the orchestrator, 2026-12-05): Godot 4.7.2 and Blender 5.3. Their paths are in TECH §1. `tools/godot.ps1` (and a matching `tools/blender.ps1`) must resolve the executable in this order: `$env:GODOT_BIN`, then the user-level environment variable (`[Environment]::GetEnvironmentVariable('GODOT_BIN','User')`), then the known install path. Agent shells may not inherit the user-level variables. Document the paths in `CLAUDE.md` → Commands.

Acceptance:
- [ ] `tools/test.ps1` runs a sample test headless and exits 0. A failing sample test exits non-zero.
- [ ] `tools/run.ps1` opens an empty window titled "Reel to Roll".
- [ ] Untyped declarations fail to parse, checked with a deliberate sample that is then removed.
- [ ] First commit made.

Notes for next agent: —

---

### M0-02 · Sim core skeleton
Status: todo · Branch: — · Workstream: CORE · Depends on: M0-01
Read: TECH §2–3

Build:
- In `src/core/`:
  - `SimWorld`, `SimSystem`, `SimCommand` plus `CommandQueue`, `SimEvent` plus `EventQueue`
  - `GameClock` (day, minute, weekday, season; 0.12 game minutes per tick)
  - `EntityStore` (int ids, kinds)
  - per-stream RNG
  - `state_hash()`, which hashes the canonical `to_dict()` output
- `src/app/sim_driver.gd` (autoload):
  - accumulator, speeds (pause/1/2/4)
  - at most 8 ticks per frame, with `sim_behind` handling
  - interpolation alpha exposed to views
- A trivial `CounterSystem` used only by tests to prove the pipeline works. Remove it once real systems exist.

Acceptance:
- [ ] Tests: clock math (day rollover, weekday, ticks to time), command validation and apply order, events drained each tick.
- [ ] Determinism test: the same seed and command list over 10,000 ticks gives an identical `state_hash`. A different seed gives a different hash.
- [ ] At 4× in a running window, game time advances 4× as fast. Checked over 60 s, within 1%.
- [ ] No Node, `Time` or `OS` references under `src/core/` (a grep test enforces this).

Notes for next agent: —

---

### M0-03 · Content database and validation
Status: todo · Branch: — · Workstream: CORE · Depends on: M0-02
Read: TECH §9 · CONTENT (all of it, for the shapes)

Build:
- `ContentDB` in `src/core/content/`: loads `data/*.json` and returns typed definition classes (`SpeciesDef`, `CropDef`, `ItemDef`, `MachineDef`, `RecipeDef`, `BuildingDef`, `DishDef`, `CustomerDef`, `StyleDef`, `DecorDef`, `ResearchDef`, `BalanceDef`).
- A validator covering required fields, types and ranges, references, duplicate ids, and reachability.
- Seed the data files with the **M1 subset**: salmon, rice, cucumber, shiso, the items involved, fillet station, rice mill, the shack restaurant parts, salmon nigiri, kappa maki, tamago nigiri, the office/local/family segments, the supplier entries, and balance constants.
- Debug hot reload on F5.
- In debug builds, a startup error panel when validation fails.

Acceptance:
- [ ] `tests/data/test_content_valid.gd` passes on the real data and fails on 5 broken fixtures, each with a clear message.
- [ ] Every number in the seeded data matches CONTENT.md.

Notes for next agent: —

---

### M0-04 · Save and load
Status: todo · Branch: — · Workstream: CORE · Depends on: M0-02
Read: TECH §8

Build:
- `SaveManager`:
  - writes `world.json.gz`, `meta.json` and `thumb.png` (taken from the current viewport when one exists)
  - atomic writes (temp file, then rename)
  - slots, plus 3 rotating autosaves
  - a `saved_at_utc` timestamp
- Schema versioning and the migration framework.
- Autosave every 5 real minutes (the focus-loss trigger comes in M0-07).

Acceptance:
- [ ] Round trip: save, then load, gives an equal `state_hash`, both right after creation and after 5,000 ticks with commands.
- [ ] A fixture save at schema 1 loads through a dummy migration to schema 2 in a test.
- [ ] Killing the process mid-save (simulated) leaves the previous save intact.

Notes for next agent: —

---

### M0-05 · Grid and placement model (sim)
Status: todo · Branch: — · Workstream: CORE · Depends on: M0-02, M0-03
Read: TECH §4.1 · GDD §7

Build:
- `WorldGrid`:
  - terrain types
  - layers (ground, building, pipe, belt)
  - land plot ownership (32 × 32)
  - footprint plus rotation helpers
- Commands: `PlaceStructure`, `RemoveStructure`, `PaintArea` (for plots), `BuyLandPlot`. They validate terrain, layer, ownership and cost.
- A starting map generator for the fixed island layout (a hand-authored height and terrain map in `data/map.json`), matching CONTENT §13 and the zones in GDD §7.

Acceptance:
- [ ] Tests:
  - placing on invalid terrain is rejected
  - overlaps are rejected unless the layers allow them
  - rotation changes the footprint correctly
  - removing a structure frees its tiles
  - an unowned plot is rejected
  - the cost is deducted
- [ ] The map generator produces the same map every time, and it includes the starting structures.

Notes for next agent: —

---

### M0-06 · Isometric camera and grid view shell
Status: todo · Branch: — · Workstream: VIEW · Depends on: M0-01 (uses stubs until M0-05 is done)
Read: ART §2 · TECH §5

Build:
- `src/view/camera/iso_camera.gd`: orthographic camera at −30° pitch and 45° yaw.
  - Pan: WASD, arrow keys and middle-mouse drag.
  - Zoom: the wheel, with orthographic size from 8 to 60.
  - Rotate: Q/E, 90° steps with a tween.
  - Smooth damping throughout.
- Terrain rendering from the WorldGrid: one MultiMesh per terrain type per chunk, using simple placeholder tile meshes.
- Mouse-to-tile picking (a ray against the ground plane), a hover highlight, and a placement ghost that turns green or red based on validity.
- InputMap actions for every binding in GDD §16.

Acceptance:
- [ ] A screenshot of the `empty` scenario shows the island terrain at the default zoom. The agent checks it against ART §2.
- [ ] After rotating, picking still returns the correct tile, covered by a unit test of the picking math.

Notes for next agent: —

---

### M0-07 · Background runtime spike (FocusManager)
Status: todo · Branch: — · Workstream: VIEW · Depends on: M0-02
Read: TECH §6 · GDD §4

Build:
- `FocusManager` autoload with the ACTIVE, UNFOCUSED and MINIMIZED states. WATCH is just a stub for now.
- Hook the focus notifications and detect minimizing.
- Apply the fps cap and toggle the render loop.
- Autosave on focus loss (debounced 60 s).
- **Measure:** game-time drift over 10 real minutes in each state, plus CPU and GPU use per state (Task Manager or `Get-Counter`). If `_process` stops while minimized, implement the threaded SimDriver fallback described in TECH §6.
- Write the findings into TECH §6 as a dated "Measured" subsection.

Acceptance:
- [ ] Game-time drift ≤ 1% after 10 minutes minimized and after 10 minutes unfocused.
- [ ] Measured CPU use is within the TECH §6 budgets, or the gap is documented with a plan.
- [ ] Focus returning restores full fps within 1 s.

Notes for next agent: —

---

### M0-08 · Scenario format and runner
Status: todo · Branch: — · Workstream: CORE · Depends on: M0-02, M0-05
Read: TECH §10

Build:
- `scenarios/<name>.json` loader: seed, commands, `advance_minutes`, camera presets, time of day.
- Command-line argument parsing in a `src/app/boot.gd`: `--scenario`, `--camera`, `--time`, `--shot`, `--quit`, `--headless-run=<days>`.
- `tools/balance.ps1` skeleton: a headless run that writes per-hour CSV rows from a metrics provider. It has few metrics for now; later tasks register more.
- Create the `empty` and `style_frame` scenarios. `style_frame` uses placeholder structures until M0-09.

Acceptance:
- [ ] `tools/balance.ps1 -Scenario empty -Days 1` writes a CSV with 24 rows and a markdown summary.
- [ ] A scenario loaded twice produces an identical `state_hash`.

Notes for next agent: —

---

### M0-09 · Art pipeline proof and style frame — **GATE G1**
Status: todo · Branch: — · Workstream: ART + VIEW · Depends on: M0-06 (M0-10 for the screenshot)
Read: ART (all of it)

Build:
- `assets/textures/palette.png`, generated by a script from ART §3, with a ramp for each swatch.
- `asset_src/blender/lowpoly_kit.py` and `tools/build_assets.ps1`.
- `assets/shaders/`:
  - `toon.gdshader`
  - the outline post-process
  - `water_sea`
  - `water_tank` (with caustics)
  - `water_paddy`
  - foliage sway
  - fish swim
- Environment: sky gradient, a sun rig with a golden-hour preset, glow, SSAO, color grading, optional tilt-shift depth of field.
- The models listed for the M0 style frame in ART §11. The bean character uses the procedural animation stubs (idle bob, sit).
- A salmon school with boids in the tank.
- Make the `style_frame` scenario match ART §13 exactly, then capture `out/screens/style_frame_overview.png`.
- **Meshy:** don't use it unless the user has answered Q3.

Acceptance:
- [ ] Every model is built from a script by `tools/build_assets.ps1` and stays within the triangle budgets (the script prints counts).
- [ ] The style-frame PNG shows every element listed in ART §13. The agent writes a self-review against ART §1–7 in the card notes.
- [ ] **The user approves the frame or gives notes.** Iterate until approved. **Don't start M1 art before then.**

Notes for next agent: —

---

### M0-10 · Screenshot harness
Status: todo · Branch: — · Workstream: VIEW · Depends on: M0-06, M0-08

Build:
- `tools/screenshot.ps1 -Scenario -Camera -Time [-Size 1920x1080]`. It launches windowed, warms up 200 ticks, waits for shaders to compile (a fixed number of frames), saves the PNG and quits.
- Camera presets per scenario (position, yaw step, zoom).
- A `-Sequence` option that saves 5 frames 0.5 s apart, for checking animation.

Acceptance:
- [ ] Running it twice in a row produces PNGs at the same size, with the same framing.
- [ ] It works when another window has focus (it doesn't need focus).

Notes for next agent: —

---

### M0-11 · Debug console and overlay
Status: todo · Branch: — · Workstream: CORE · Depends on: M0-02, M0-08
Read: TECH §10

Build:
- The backtick console with the commands in TECH §10. It's extensible: systems register their own commands.
- The F3 overlay: fps, tick ms (average and p99), ticks behind, entity counts, focus state.
- `tools/bench.ps1` skeleton: runs a scenario for N seconds and writes `out/bench/<scenario>.md`.

Acceptance:
- [ ] `ff 1d` on the empty scenario advances one game day. `speed 16` works in debug builds.
- [ ] `tools/bench.ps1 -Scenario empty` writes a report.

Notes for next agent: —
