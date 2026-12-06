# M0: Foundation

Goal: an empty but solid project. Agents can build, test, screenshot and benchmark it, and the visual style is proven and approved.

Card format: **Status** is one of todo, in-progress, review or done. **Branch** is the agent's working branch.

---

### M0-01 · Repo, Godot project and tooling
Status: review · Branch: task/M0-01-repo-tooling · Workstream: CORE · Depends on: —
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
- [x] `tools/test.ps1` runs a sample test headless and exits 0. A failing sample test exits non-zero.
- [x] `tools/run.ps1` opens an empty window titled "Reel to Roll". In debug builds the engine shows it as "Reel to Roll (DEBUG)", see the notes.
- [x] Untyped declarations fail to parse, checked with a deliberate sample that is then removed.
- [x] First commit made.

Notes for next agent:
- **What exists.**
  - Godot 4.7.2 project with the TECH §1 settings. The engine version is pinned as `project_sushi/engine/godot_version` in `project.godot`.
  - GUT 9.7.1 (the GUT line for Godot 4.7).
  - `tools/common.ps1`, `godot.ps1`, `blender.ps1`, `run.ps1` and `test.ps1`.
  - Two permanent tests in `tests/integration/`:
    - `test_project_settings.gd` guards the locked settings and the pinned engine version.
    - `test_scripts_parse.gd` loads every `.gd` file under `src/` and `tests/` (skipping `tests/fixtures/`), so a parse error anywhere fails the run. Put deliberately broken `.gd` fixtures in `tests/fixtures/`.
- **Calling the scripts from Git Bash.** Windows' execution policy here is Restricted, so plain `powershell -File tools/test.ps1` refuses to run. Use `powershell -NoProfile -ExecutionPolicy Bypass -File tools/test.ps1`.
- **Fresh worktrees.** `.godot/` is missing there, and without the class_name cache `extends GutTest` fails. `test.ps1` and `run.ps1` run `--headless --import --quiet` first, whenever `.godot/` is missing or a fingerprint of the project files has changed. The fingerprint skips dot-folders, folders holding a `.gdignore`, and `*.md`. It takes about 4 to 8 s and is skipped when nothing changed. A brand-new `class_name` resolves right after it (checked). Use `-Import` to force it.
- **GUT gotchas.**
  - GUT 9.7.1 **skips a test script that fails to parse, only warns, and exits 0**. `test.ps1` therefore scans `out/logs/test.log` for `Parse Error`, `Failed to load script` and `Ignoring script`, and fails on them. It also fails when no tests ran, for example when `-Filter` is mistyped.
  - In GUT 9.7, doubles return the type's default value instead of null (a GUT breaking change made for 4.7).
- **Window title.** In debug builds (the editor exe we run with), Godot 4.7 itself appends " (DEBUG)" to the main window's title, even after setting `Window.title`. Release exports show plain "Reel to Roll". I didn't hack around it.
- **Typing rules that `untyped_declaration=error` enforces in 4.7** (checked):
  - Every var, parameter and return type, including `-> void`.
  - `for` loop variables, written as `for k: String in ...`.
  - Lambda parameters and lambda return types.
  - `:=` inference counts as typed.
- **Warnings.**
  - Headless runs never print `unsafe_*` or other warnings. Only errors print, so the "no new warnings" check needs the editor.
  - Changing warning levels at runtime with `ProjectSettings.set_setting` has no effect.
  - A root `override.cfg` does work, for example `[debug] gdscript/warnings/unsafe_method_access=2`. Combined with `godot --headless --path . --check-only -s res://file.gd`, which exits 1 on parse errors, it would make a lint tool. Not built. `/override.cfg` is git-ignored.
- **4.7 settings.** `debug/gdscript/warnings/directory_rules` replaced `exclude_addons`. Its default, `{"res://addons": 0}`, excludes addons, so GUT's untyped code is fine.
- **`user://` is shared by every worktree**: `%APPDATA%\Godot\app_userdata\Reel to Roll`. Tests that write files (save tests, for example) should use a unique subfolder per run.
- **Windows and PowerShell 5.1 gotchas** (also in the header of `tools/common.ps1`):
  - Keep `.ps1` files ASCII-only.
  - Don't use `2>&1` on native exes.
  - `Start-Process -PassThru` needs `$p.Handle` touched before `ExitCode` works.
  - `Start-Process -ArgumentList` doesn't quote arguments, which `ConvertTo-ArgumentString` handles.
  - Python's `Path.write_text` on Windows writes CRLF. Use `write_bytes` or `newline='\n'`. The repo is LF (`.gitattributes`).
- **Language.** The editor-side import prints localized text (German on this machine). `--quiet` hides it. Runtime and GUT output is English.
- **Scene uid.** `src/app/main.tscn` has no `uid=` yet. The editor adds one the first time it saves the scene, which is harmless.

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
Status: review · Branch: task/M0-09-art-pipeline · Workstream: ART + VIEW · Depends on: M0-06 (M0-10 for the screenshot)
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
- **Orchestrator change (2026-12-05):** the sim can't place tanks, crops or restaurants until M1. So build the style frame as a **hand-assembled showcase scene**, `src/debug/style_lab/style_frame.tscn`, not as a sim scenario. Its camera must match ART §2. Capture `out/screens/style_frame_overview.png` from it. Rebuilding it as a real `style_frame` scenario moves to M1-16.
- **Meshy:** don't use it unless the user has answered Q3.

Acceptance:
- [x] Every model is built from a script by `tools/build_assets.ps1` and stays within the triangle budgets (the script prints counts).
- [x] The style-frame PNG shows every element listed in ART §13. The agent writes a self-review against ART §1–7 in the card notes.
- [ ] **The user approves the frame or gives notes.** Iterate until approved. **Don't start M1 art before then.**

Notes for next agent:
- **Run the style lab.** `tools/style_lab.ps1 [-Camera overview|default|tank|interior|paddy|coast|rotated] [-Hour 17.5] [-Zoom n] [-NoDof] [-NoOutline] [-Interactive]` writes `out/screens/style_frame_<camera>.png` at 1920 × 1080. The scene is `src/debug/style_lab/style_frame.tscn`, hand-assembled, not a scenario (M1-16 rebuilds it). In `-Interactive` mode, keys 1–7 switch presets, `[` and `]` change the hour, and T and O toggle tilt-shift and outlines. The capture helper (`style_lab_capture.gd`) is local to the lab; the generic `--shot` harness belongs to M0-06/M0-10.
- **Add a model.**
  - Write `asset_src/blender/<family>/<name>.py`: `import lowpoly_kit as K`, then one function per model that builds parts (`m.part(name, origin=, parent=)`) from primitives (`box`, `cylinder`, `ring`, `lathe`, `sphere`, `capsule`, `prism`, `tube`, `blob`, `plane`, `disc`), and end with `K.main({"<category>_<name>": (fn, "<budget kind>")})`.
  - Coordinates are **Godot space** (Y up, front −Z, pivot at the bottom centre); the kit converts to Blender.
  - Colours are palette refs: `paint="wood_mid"`, `"wood_mid:2"` for tone 2, plus `top=`, `bottom=` or `fn(center, normal)` rules. Materials are slot names: `palette` (default), `mat_foliage`, `mat_water`, `mat_glass`, `mat_emissive`.
  - `tools/build_assets.ps1 [-Only <name>]` builds the model, prints triangle counts against ART §5 and fails when a model is over budget. Animated parts are separate parts with their own origin (see the well pump's `wheel`).
  - In Godot, `ModelLibrary.instantiate("<name>")` swaps the slot materials for the shared ones in `assets/materials/`. Use `ModelLibrary.mesh()` for a MultiMesh.
- **Palette.** 16 × 16 cells of 16 px, 4 tone columns each (0 light, 1 base = the ART hex, 2 shade, 3 deep; the shade tones lean toward the plum shadow tint). The alpha channel is the emission mask.
  - Swatch names, in ART §3 order: `sea_deep sea_mid sea_shallow sea_foam sand_light sand_dark grass_light grass_mid grass_dark soil stone paddy_water rice_young rice_ripe cucumber avocado wasabi wood_light wood_mid wood_dark roof_red roof_teal noren_indigo paper salmon tuna_red otoro_pink hamachi_cream rice_white nori ginger_pink tamago steel glass_tint lantern_glow* neon_pink* neon_cyan* outline shadow_tint ui_paper ui_ink ui_accent ui_good ui_warn ui_bad`. The ones marked * are emissive.
  - **Proposed additions** (not yet in ART §3; confirm at G1): `skin_light skin_mid skin_tan skin_deep steel_dark`.
  - Key swatches in row 15 (`key_skin key_outfit key_hair key_accent`) are recoloured per instance by `toon_character.gdshader`.
  - The source of truth is `asset_src/blender/palette_def.py`. `src/view/common/palette.gd` (`Palette.color/uv`) reads the generated `palette.json`.
- **Shaders and their parameters** (in `assets/shaders/`; the shared materials are in `assets/materials/*.tres`):
  - `toon_common.gdshaderinc`: `band_lit_threshold`, `band_mid_threshold`, `band_mid_level`, `band_softness`, `shadow_tint` + `shadow_tint_strength`, `rim_color/strength/power`, `glow_energy` (lanterns; set by the rig), and the caustic settings.
    - Per-instance uniforms: `fade` (dithered cutaway fade) and `caustics` (tank floors).
    - `toon.gdshader` is the generic toon. `toon_character.gdshader` adds `key_*` instance colours. `foliage_sway.gdshader` adds `sway_amplitude/speed/height`, `wind_dir`.
    - `fish_swim.gdshader` adds `body_half`, `beat_hz`, `amplitude` and `wave_count`. Its MultiMesh custom data is phase, speed and stress (stress desaturates by up to 30%).
  - `outline_post.gdshader`: `line_width_px` (1.5 at 1080p, scales with height), `depth_threshold`, `normal_threshold`, `crease_strength`, `opacity`, `surface_tint`, `soft_line_strength`.
    - **Outline mask convention:** a surface that writes `ROUGHNESS` below 0.8 gets soft lines and no creases (foliage writes 0.6); toon surfaces write 1.0.
  - `water_sea`: the depth bands `shallow_depth`/`deep_depth`, `foam_width`, `ring_depth/speed`, `wave_*`, `streak_strength`, `sparkle_strength`.
  - `water_tank`: `fog_density`, `min/max_alpha`, `ripple_*`, `light_level`, and `murk` (for M1-02 clarity).
  - `water_paddy`: `base_alpha`, `reflect_strength`, `shimmer_strength`, and `rain` (rings).
  - `glass`: `rim_*`, `glint_*`. `sky_gradient`: top, horizon and bottom colours.
  - `vignette_post`: `strength`, `start`, `softness`.
- **Outline technique:** a full-screen quad (`ScreenPostFx`, `src/view/environment/screen_post_fx.gd`).
  - Its spatial shader pins it to the screen. It reads the depth buffer (a second-derivative test, so flat planes never get lines) and the normal-roughness buffer, and draws only on the near side of silhouettes.
  - It uses `render_priority −128`, so it draws first in the transparent pass, and water and glass draw over it.
  - I chose it over a `CompositorEffect` because it's one small `.gdshader`, works with any camera, and needed no RenderingDevice code. Toggle it with `ScreenPostFx.outlines_enabled`.
  - It needs Forward+.
- **Environment:** `TimeOfDayRig` (`src/view/environment/time_of_day_rig.gd`).
  - Set `hour`. 17.5 is the golden-hour preset.
  - Keyframes: dawn, day, golden hour, dusk, night. It also drives lantern glow, rim colour and tank water brightness.
  - It holds scene-local Environment settings: linear tonemap, glow above an HDR threshold of 1.05, low SSAO, a 1D grading LUT with lifted plum shadows and slightly warm highlights, `adjustment` contrast 1.04 and saturation 1.08.
  - Tilt-shift is DOF through `CameraAttributesPractical`. It **does work with the orthographic camera** in 4.7. Set `focus_distance` to the camera distance.
  - The sun uses `SHADOW_ORTHOGONAL`. Keep the camera close (30 m here) and `shadow_distance` at about 50, or shadow edges go jagged.
  - **No project settings were changed.** The style lab sets MSAA 4× on its own viewport.
- **Reusable view scripts.**
  - `FishSchool` (`src/view/fish/fish_school.gd`): a MultiMesh school using boids with 7 neighbours per fish, a circular current and soft cylinder bounds. Styles: `cruise`/`tight`/`creep`. Exports: `count` (max 40), `radius`, `y_min/y_max`, `fish_scale`, `stress`, `seed_value`. `simulate(dt)` pre-warms. M1-02 should profile 30 tanks; the per-frame cost is in GDScript.
  - `BeanLook.build({role, hair, skin, outfit, hair_color, accent})` returns a dressed bean. `BeanAnimator` (states IDLE, SIT, WORK, WALK, plus blinking every 2–6 s) finds `body`, `eye_l/r` and `hand_l/r` by name. The bean model is pre-scaled (1.15, 0.92, 1.15) in `bean.py`, so its hair and hats keep fitting.
  - `StyleFrameRestaurant.set_cutaway(shack, ["wall_front", "wall_left"], hide_roof)` shows a cutaway: every shack wall has a `_stub` twin (D4).
  - The code-built terrain look reference is `src/debug/style_lab/style_lab_terrain.gd`: a flat grass plateau, a turf lip (grass_dark over soil), a sand slope under the sea and a paddy basin with bunds. M0-06 can copy the heights and swatches.
- **Triangle counts** (budget):
  - Terrain props: rocks 100 / 56 / 114, bushes 260 / 246, tuft 40 (prop ≤ 600).
  - `tank_round` 1,990 (machine ≤ 2,000).
  - `fish_salmon` 300 (fish ≤ 400).
  - Pipes: straight 156, corner 236, T 292, cross 328 (prop ≤ 600).
  - `machine_well_pump` 828.
  - Rice stages 243 / 324 / 531.
  - `building_shack` 2,826, which includes both full and stub walls (≤ 4,000).
  - `restaurant_counter` 740, `restaurant_stool` 440, `machine_rice_cooker` 642, `decor_lantern_paper` 584.
  - `char_bean` 876, hair 160–248, accessories 56–256. A dressed chef is 1,312 (character ≤ 1,500).
- **Meshy:** not used. The scripted salmon and accessories read well at game scale. 0 generations, 0 credits.
- **Gotchas.**
  - **Blender 5.3 and the kit.**
    - Bevel the edges in insertion order (a dict, not a `set`), or the export bytes change between runs.
    - `tank_round.glb` is still not byte-identical between builds. The geometry and normals are identical (checked); only the vertex order inside a rotated, bevelled primitive varies.
    - Pass `--python-exit-code 1`, or Python errors exit 0.
  - **Godot 4.7.**
    - `SurfaceTool` and `ArrayMesh` front faces are **clockwise**.
    - The normal-roughness buffer stores roughness plainly in `.w` (checked).
    - `hint_screen_texture` holds only the opaque pass.
    - Varyings must be written in `vertex()`/`fragment()`, not in helper functions.
- **Self-review against ART §1–7 and §13** (final: `out/screens/style_frame_overview.png`; history `style_frame_v1.png` … `v5.png`).
  - *Strengths:*
    - It reads as a warm toy diorama: tilt-shift bands, soft plum outlines with no artifacts on flat ground, and long violet-tinted golden-hour shadows.
    - The coast has a crisp foam line, a turquoise shallow band and drifting crests.
    - The tank clearly shows salmon, floor caustics and a glass rim.
    - Every machine has a distinct silhouette and accent colour: the red well roof, the teal tank band, the red valve.
    - The cutaway shack reads instantly: warm lit interior, noren, glowing lantern with a light pool, chef with hachimaki, two cute customers with faces.
    - Everything stays on the palette. Dusk and night shots (`style_frame_dusk.png`, `style_frame_night.png`) show the rig and the window and lantern glow.
  - *Weaknesses:*
    - The lawn is a large flat green; it is uniform on purpose, because tone patches exposed the grid.
    - The coastline is blocky (axis-aligned tile steps).
    - The paddy water reads a little grey, and the branch pipe stops just short of the bund.
    - The chef's face only just clears the neta case.
    - At default zoom 22 the beans and fish are small, and the sea crest marks look busy.
    - The sea has no visible depth gradient far from shore.
    - There is no steam from the rice cooker and no fireflies (night).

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
