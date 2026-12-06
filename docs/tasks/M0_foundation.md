# M0: Foundation

Goal: an empty but solid project. Agents can build, test, screenshot and benchmark it, and the visual style is proven and approved.

Card format: **Status** is one of todo, in-progress, review or done. **Branch** is the agent's working branch.

---

### M0-01 · Repo, Godot project and tooling
Status: done · Branch: task/M0-01-repo-tooling · Workstream: CORE · Depends on: —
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
Status: done · Branch: task/M0-02-sim-core · Workstream: CORE · Depends on: M0-01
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
- [x] Tests: clock math (day rollover, weekday, ticks to time), command validation and apply order, events drained each tick.
- [x] Determinism test: the same seed and command list over 10,000 ticks gives an identical `state_hash`. A different seed gives a different hash.
- [x] At 4× in a running window, game time advances 4× as fast. Checked over 60 s, within 1%.
- [x] No Node, `Time` or `OS` references under `src/core/` (a grep test enforces this).

Evidence (2026-12-06):
- `tools/test.ps1`: 11 scripts, 86 tests, 824 asserts, all pass in about 1.5 s.
- Determinism (`tests/integration/test_determinism.gd`): 10,000 ticks with 60 logged commands, some of them rejected. The same seed gives the same hash (1852751090292468178 for seed 20261205). A different seed, or a changed command, gives a different hash. Replaying the log after a JSON round trip, and saving then reloading at tick 5,000, both give the same hash.
- 4× with injected deltas (`tests/integration/test_sim_driver.gd`): 60 s at 60 fps gives a ratio of 4.005. 60 s of jittery 5–40 ms frames at 4× gives 288.00 game min (expected 288). 20 fps at 4× is also within 1%.
- 4× in a real window: `powershell -ExecutionPolicy Bypass -Command "& ./tools/run.ps1 -GameArgs @('--sim-speed=4','--sim-rate-probe=60')"` printed `wall 60.004 s, ticks 2400 (clock 2400, 288.00 game min), expected 2400.2, ratio 0.99993 -> PASS`.
- Purity (`tests/integration/test_sim_purity.gd`): scans `src/core/` and `src/sim/` with comments and strings stripped. It bans Node classes, `get_tree(`, `$Node`, `Time.`, `OS.`, `Engine.`, `Performance.`, `Input`, engine servers, the global RNG functions, `signal` / `emit_signal`, deferred calls and `await`. It self-tests 12 allowed and 17 banned snippets.

Notes for next agent:
- **What exists.**
  - `src/core/`: `SimWorld`, `SimSystem` (abstract), `TickOrder` (named slots), `CommandSystem` + `ClockSystem` (built into every world), `SimCommand` (abstract), `CommandQueue`, `CommandRegistry`, `SimEvent`, `EventQueue`, `GameClock`, `EntityStore`, `RngStreams`, `Canonical` (canonical text and hash), `DataRead` (typed readers for JSON-shaped data), `ScriptCatalog` (class discovery), `TickAccumulator` (pure stepping maths).
  - `src/app/sim_driver.gd`: the `SimDriver` autoload (in `project.godot` under `[autoload]`). `src/debug/sim_rate_probe.gd`: wall-clock check used by `--sim-rate-probe`.
  - Tests: `tests/sim/test_{game_clock,commands,events,entity_store,sim_world,tick_accumulator}.gd` and `tests/integration/test_{determinism,sim_driver,sim_purity}.gd`. Test-only `CounterSystem` and `CounterAddCommand` are in `tests/support/`. Nothing in `src/` references them; delete them once real systems cover the same ground.
- **API overview.**
  - **World.** `SimWorld.new(seed)` is a bare world with only `commands` and `clock`, which tests use. `SimWorld.create_default(seed)` adds every non-abstract `SimSystem` under `res://src/sim/`. Main calls:
    - `world.step()` runs one tick of 0.12 game minutes.
    - `world.fast_forward_step(30.0)` is a minimal hook for M4.
    - `world.rng(&"stream")` is the only randomness allowed.
    - `world.system(&"water") as WaterSystem` looks up another system.
    - `world.to_dict()`, `world.load_dict(d)` (into a world that already has its systems), `SimWorld.from_dict(d)` (builds a default world, then loads).
    - `world.state_hash()`.
  - **Adding a system.** Create a file under `src/sim/<domain>/` with a `class_name` that `extends SimSystem`. Override `system_id()` (stable, it keys the save), `order()` (return `TickOrder.CROPS` etc., or `TickOrder.JOBS + 10` to sit between slots), `tick`, `fast_forward`, `save_state` and `load_state`. There is no list to edit: `ScriptCatalog` finds it through Godot's global class list. `_init()` must take no arguments. Don't store the world in the system; it's passed into every call.
  - **Adding a world field** (M0-03 `content`, M0-05 `grid`, ...). Declare it in `SimWorld`, create it in `_init`, and add it to `to_dict()` and `load_dict()` only if it is state. `content` isn't state, so keep it out of `to_dict()`.
  - **Adding a command.** Create a `class_name` that `extends SimCommand` anywhere under `src/`. Implement `type_id()` (stable, it's written into logs), `validate(world) -> String` ("" means OK, otherwise a reason for the player), `apply(world)`, `args_to_dict()` and `args_from_dict()`. `CommandRegistry.shared()` finds it automatically. A log entry is `cmd.to_dict()`, which gives `{"type", "args"}`; read it back with `SimCommand.from_dict(d)`. Commands are validated and applied one at a time in push order at the start of the next tick. They emit `command_applied` / `command_rejected` events with `{"type", "command", "reason"}`. Commands that systems push during a tick apply on the next tick.
  - **Events.** Push with `world.events.push(&"type", entity_id, {...})`. They're stamped with `world.tick`. Later systems read the same tick's events with `world.events.of_type(...)`. The queue is cleared at the start of every tick, so nothing piles up headless. `SimDriver` drains after each tick and emits `ticks_advanced(ticks, events)` once per frame.
  - **Views and UI.** `SimDriver.world` (read only), `SimDriver.alpha` (0..1 interpolation), `SimDriver.push_command(cmd)`, `set_speed(x)`, `set_paused(b)`, `toggle_pause()`. Signals: `ticks_advanced`, `speed_changed`, `world_changed` and `sim_behind_changed`. `SimDriver` has `process_priority = -1000`, so the world is already stepped when a view's `_process` runs. `SimDriver.set_world(w)` installs a scenario or loaded world.
  - **Clock.** `GameClock.ticks` is the only state. A new world starts on day 1 at 06:00, weekday 0, spring, year 1. `hour()`, `minute()`, `day()`, `weekday()`, `is_weekend()` (weekdays 5 and 6), `season_id()`, `year()`. Helpers: `GameClock.ticks_at(day, h, m)`, `skip_to_time_of_day(h, m)` (for `--time` and the console), `ticks_from_minutes()`. Events: `hour_started`, `day_started`, `season_started`.
- **For M0-04 (save).**
  - `world.to_dict()` is the body of `world.json`; wrap it with `"schema"`.
  - The 64-bit seed and RNG states are written as decimal strings, because JSON numbers are doubles. Every other number may come back as a float, which `DataRead` and `Canonical` handle.
  - A JSON round trip followed by `load_dict` already gives an equal `state_hash`, and both worlds keep running identically. `test_load_dict_restores_state_and_the_future` and the mid-run reload in `test_determinism.gd` show this.
  - Queued commands are part of the state. Loading them back uses `CommandRegistry.shared()`.
- **For M0-07 (focus).**
  - `advance_frame(delta)` is the single stepping entry point, so it can move to a thread if needed.
  - `SimDriver.stepper.max_ticks_per_frame` (default 8) and `max_backlog_ticks` can be raised while minimized. Below 5 fps at 4×, the cap of 8 drops time.
  - `--sim-rate-probe=<seconds>` measures drift for any duration; it can drive the 10-minute runs.
- **For M0-08 (boot).**
  - `SimDriver` reads two debug user args itself: `--sim-speed=<x>` and `--sim-rate-probe=<s>`. `boot.gd` may take them over.
  - `test_determinism.gd` shows the replay pattern: push each logged command before its tick's `step()`.
- **Gotchas.**
  - **Sorting StringNames.** `Array.sort()` and `<` on StringNames use pointer order, not alphabetical order (checked in 4.7.2). Sort by `String(name)`. Every list in this API is already sorted that way.
  - **`unsafe_*` warnings in 4.7.** Passing any Variant (`dict.get(...)`, `arr[i]`) to a typed parameter, `int()` or `str()`-like constructors, or even to GUT's untyped `assert_eq`, warns. So does `x as Foo` on a Variant. Assign to a typed local first, or use `DataRead.as_int(...)` and friends. M0-01's `test_project_settings.gd` has 9 such warnings, which I left alone.
  - **Integer division.** Function-level `@warning_ignore("integer_division")` doesn't cover the body in 4.7. Annotate the statement, or use `@warning_ignore_start` and `@warning_ignore_restore`.
  - **Warnings lint.** I checked every M0-02 file with a root `override.cfg` (git-ignored) that sets all `debug/gdscript/warnings/*` to 2, plus `tools/test.ps1`: a warning then becomes a parse error that the script reports. Every M0-02 file is clean under it. `--check-only -s` can't resolve autoload names ("Identifier not found: SimDriver"); real runs are fine.
  - **Arrays through `-File`.** `powershell -File tools/run.ps1 -GameArgs 'a','b'` passes ONE joined string. Use `powershell -ExecutionPolicy Bypass -Command "& ./tools/run.ps1 -GameArgs @('a','b')"`.
  - **GUT.** `push_error` and `push_warning` fail a test unless you assert them (`assert_push_error("text")`).
- **Decisions** (small gaps, decided here).
  - **Discovery, not a central list.** Systems and commands are found through `ProjectSettings.get_global_class_list()`, limited to `res://src/sim/` and `res://src/`, so parallel tasks never edit a shared registration list. Systems are ordered by `TickOrder` slot, then by id.
  - **The clock is its own state**, separate from `world.tick`, so debug `time` and scenario `--time` can set it. A new world starts on day 1, 06:00, spring. `DEFAULT_START_HOUR` is a code placeholder that could move to `balance.json`.
  - **The world seed is `world_seed`, not `seed`**, because `seed` would shadow a global function. TECH §3.1 says `seed`.
  - **`SimEvent` carries a `tick` field**, an addition to TECH §3.5.
  - **Commands are validated at apply time**, in order. Rejections become `command_rejected` events, and nothing is lost silently.
  - **Backlog before dropping.** The accumulator keeps up to 8 ticks of backlog before it drops time, so a single hitch is caught up instead of being lost.

---

### M0-03 · Content database and validation
Status: done · Branch: task/M0-03-content-db · Workstream: CORE · Depends on: M0-02
Read: TECH §9 · CONTENT (all of it, for the shapes)

Build:
- `ContentDB` in `src/core/content/`: loads `data/*.json` and returns typed definition classes (`SpeciesDef`, `CropDef`, `ItemDef`, `MachineDef`, `RecipeDef`, `BuildingDef`, `DishDef`, `CustomerDef`, `StyleDef`, `DecorDef`, `ResearchDef`, `BalanceDef`).
- A validator covering required fields, types and ranges, references, duplicate ids, and reachability.
- Seed the data files with the **M1 subset**: salmon, rice, cucumber, shiso, the items involved, fillet station, rice mill, the shack restaurant parts, salmon nigiri, kappa maki, tamago nigiri, the office/local/family segments, the supplier entries, and balance constants.
- Debug hot reload on F5.
- In debug builds, a startup error panel when validation fails.

Acceptance:
- [x] `tests/data/test_content_valid.gd` passes on the real data and fails on 5 broken fixtures, each with a clear message.
- [x] Every number in the seeded data matches CONTENT.md.

Evidence (2026-12-06):
- `tools/test.ps1`: 22 scripts, 180 tests, 1,724 asserts, all pass.
- `tests/data/test_content_valid.gd`: `data/` loads with 0 errors. There are 7 broken fixtures (`tests/fixtures/content_broken/*`), each overlaid on the valid base `tests/fixtures/content_min/`. Each one produces exactly one asserted line:
  - `species.json [salmon] grow_days: missing required field`
  - `crops.json [rice] yield_per_tile: expected a whole number, got "6"`
  - `dishes.json [salmon_nigiri] base_price: must be >= 0, got -240`
  - `dishes.json [salmon_nigiri] ingredients[0].item: unknown item "tuna_portion"`
  - `items.json [rice]: duplicate id (first defined at entry #5)`
  - `items.json [wasabi]: unreachable: no species, crop, recipe or supplier offer provides it`
  - `research.json: invalid JSON at line 3: Expected ','`
- `tests/data/test_content_numbers.gd` checks every number in the seeded data against CONTENT §1–3, §5–8, §11 and §13. That includes the key ones: salmon 3 d, 20 per tank, 12 portions; rice 2 d; salmon nigiri 240; 20,000 starting coins. It also pins the id list, so the data is exactly the M1 subset.
- `tests/data/test_content_db.gd` covers the rest:
  - 7 errors from a single entry are all reported
  - nested field paths
  - file-level problems
  - balance sections
  - recipe groups without a machine
  - reachability through recipe chains
  - accessors and the fingerprint
  - `world.content` is shared and is neither hashed nor saved
- `tests/integration/test_content_debug.gd` covers the startup panel, F5 bound to `debug_reload_content`, a failed reload (the old content is kept), and a good reload (content installed, panel hidden, state hash unchanged).
- Screenshot `out/screens/m0-03_content_errors.png`: run `tools/run.ps1 -Shot out/screens/m0-03_content_errors.png --content-overlay=res://tests/fixtures/content_broken/wrong_type`. I checked the image: the panel is readable at the top and the game is visible underneath.
- Warnings lint: I ran every `debug/gdscript/warnings/*` at 2 through a temporary root `override.cfg`, except `return_value_discarded`, which the project turns off. No file of this task warns. Only M0-01's 9 known warnings in `test_project_settings.gd` remain. I removed the override afterwards.

Notes for next agent:
- **What exists.**
  - `src/core/content/`:
    - `ContentDB`: accessors and loading.
    - `ContentLoader`: reads the files, parses them, catches duplicate ids.
    - `ContentValidator`: references, recipe groups, reachability.
    - `ContentEntryReader`, on top of `ContentValueChecks`: typed field reads that collect errors.
    - `ContentText`: id format and message formatting.
    - `ContentError`, `ContentRef`.
    - `defs/`: one class per table, plus `ItemAmount`, `TimeWindow`, `ArrivalWindow` and `BalanceDef`.
  - `data/*.json`: the M1 subset. `decor.json` and `research.json` are empty arrays.
  - `src/debug/content_debug.gd`: the `ContentDebug` autoload. `src/debug/content_error_panel.gd`.
  - `project.godot` gains the autoload line and the `debug_reload_content` action (F5).
- **How systems read content.** Use `world.content` (a `ContentDB`). Never cache definitions across ticks: the F5 hot reload swaps `world.content`, and live entities pick up the new numbers on the next tick.
  - Typed lookups: `content.species(&"salmon")`, `crop`, `item`, `machine`, `recipe`, `building`, `dish`, `customer`, `style`, `decor`, `research`, `supplier_offer(item)`. Each returns null for an unknown id.
  - Lists, sorted by id: `all_species()`, `all_items()`, and the matching `all_*` for every other table.
  - `content.balance()` returns `BalanceDef` and is never null.
  - Derived lookups: `machines_for_group(g)`, `recipes_in_group(g)`, `recipes_making(item)`, `recipes_using(item)`, `dishes_at_station(s)`, `supplier_price(item)` (-1 when the supplier doesn't sell it).
  - Generic access: `def(table, id)`, `defs(table)`, `ids(table)`.
  - Definitions are read-only. Never modify one.
- **How worlds get content.** `SimWorld._init` sets `content = ContentDB.shared()`, which loads `res://data` once, caches it, and reports a `push_error` if it is invalid. `SimWorld.create_default(seed, content)` takes other content (tests, tools). Content is not in `to_dict()` or `state_hash()`. `content.fingerprint`, 12 hex digits of the loaded JSON, is available for diagnostics. M0-04 can write it to `meta.json` if useful. I didn't put it in the state.
- **Loading API.**
  - `ContentDB.load_all(dir := "res://data", overlay_dir := "")`: files in the overlay replace same-named files.
  - `ContentDB.from_texts({file: json})` and `ContentLoader.read_dir(dir)`.
  - `db.is_valid()`, `db.errors` (`Array[ContentError]` with `file`, `entry`, `field`, `message`), and `db.error_lines()` (`file [entry] field: message`).
  - Loading never stops early.
- **Adding a field.**
  - Add a typed `var` with a `##` doc to the def.
  - Read it in the def's `static func read(r)` with the reader: `req_/opt_string|int|float|bool|enum|ref|key`, `enum_list`, `tag_list`, `ref_list`, `ref_int_map`, `opt_size`, `req_unlock`, `object(s)`, `ItemAmount.read_list`, `TimeWindow.read_list`.
  - Put it in the JSON.
  - Unknown keys are errors, which catches typos. Keys starting with `_` are comments (`"_note"`).
  - References made with `req_ref` / `opt_ref` / `ref_list` are checked automatically once everything has loaded.
  - Add any cross-field check in `read()` with `r.error(field, msg)`, and any cross-table check in `ContentValidator`.
- **Adding a table.**
  1. Add a `[table, "file.json", "noun"]` row to `ContentDB.TABLES`.
  2. Write a def class `extends ContentDef` with `static func read(r)`.
  3. Add a `match` branch in `ContentLoader._read_def`.
  4. Add a typed accessor pair to `ContentDB`.
  5. Add the file to `data/` and to `tests/fixtures/content_min/`, where `[]` is fine.
- **Adding a balance constant.** Add a field to `BalanceDef`, read it in its section's branch of `read_section`, and put it in that section of `balance.json` with a CONTENT note.
- **Data model decisions** (small gaps, decided here).
  - **Fillet output is a recipe.** Portions and by-products live in `recipes.json` (`fillet_salmon`, group `fillet`), not on the species, so there is one place per number. A species links to it through `harvest_item` (`content.recipes_using(species.harvest_item)`).
  - **Time per batch is on the machine** (`MachineDef.minutes`), because CONTENT gives one time per machine. The pickling station, for example, has 3 recipes and a single time of 120. Dishes are made by machines whose `recipe_group` equals the dish's `station` (`nigiri`, `maki`).
  - **Supplier entries are keyed by item id** (`{"id": "rice", "price": 12}`). Fry cost `SpeciesDef.fry_cost` each. Seeds cost `balance.seed_price_per_tile` (5).
  - **Styles.** `styles.json` holds all 5 styles from CONTENT §9 so that the segments' `style_affinity` resolves. "+" is stored as 1 and "++" as 2.
  - **Values CONTENT doesn't give** are left out rather than invented:
    - Kitchen station, counter and fridge sizes default to 1 × 1.
    - Counter and fridge have no `cost`, so `cost = -1` and `has_cost()` is false.
    - Kitchen stations have no running cost, so it is 0.
    - Fridge capacity is missing.
    - M1-09 and M1-12 should add these values to CONTENT and the data together.
  - **Item decay classes.** Whole salmon, roe and fish scraps are `seafood`. Egg is `produce`. Rice, bran, paddy rice, vinegar, nori, sugar, pellets and shari are `none`. Shari has `hold_hours: 3`. M1-05 may revise this.
  - **Customers.** The office evening peak (18–20, "light") is weekdays only, like the lunch peak. Unmarked peaks are `normal` strength. Turning strengths into numbers is M1-10's job. `likes` are free-form tags. "Kid-friendly" became `kid`, to match the dish tags.
  - **Cucumber.** CONTENT says "yes (3 harvests)", so `max_harvests: 3`. The M1-03 card says "regrows 3 times". M1-03 should settle which one is meant. Shiso "regrows" with no limit (`max_harvests` 0).
  - **Unlocks.** `unlock` is `"start"` or a research id. Research ids are the CONTENT codes in lower case (`a1`, `ag1`, `k1`). Compound unlocks ("A1 + K1", "4★") need an extension in M3.
  - **Not seeded,** because they are outside the card's list: round tank, well pump, sea intake, storage shelf, cold storage, compost, plot types. M0-05, M1-01 and M1-05 add them, and compost needs a reachability source such as a balance `spoiled_item`. Machine tiers ("rice mill tier 2 no operator") are not modelled.
- **Debug.**
  - At startup, debug builds show the panel if the shared content is invalid.
  - F5 reloads `data/`. Valid content goes into `ContentDB.shared()` and `SimDriver.world.content`, and the autoload emits `content_reloaded(db)`. Invalid content is not installed, and the panel lists the errors.
  - Game args `--content-dir=<res path>` and `--content-overlay=<res path>` load other content even when it is invalid. Use them to view a broken fixture.
  - Tests can set `target_world` on their own instance of the script.
- **Gotchas.**
  - `JSON.get_error_line()` is 0-based in 4.7. The loader adds 1.
  - `str(-1.0)` is `"-1.0"`. Use `ContentText.format_number`.
  - JSON numbers are floats. The reader's int reads reject 2.5 but accept 2.0.
  - `ContentDB.shared()` is a static cache. Tests that call `set_shared` must restore it (see `test_content_debug.gd`).
  - An export build must include `data/*.json` in the export filter (M6).
  - In a list, shape errors (`inputs[1]: expected an object`) are reported before the errors inside its items.

---

### M0-04 · Save and load
Status: done · Branch: task/M0-04-save-load · Workstream: CORE · Depends on: M0-02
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
- [x] Round trip: save, then load, gives an equal `state_hash`, both right after creation and after 5,000 ticks with commands.
- [x] A fixture save at schema 1 loads through a dummy migration to schema 2 in a test.
- [x] Killing the process mid-save (simulated) leaves the previous save intact.

Evidence (2026-12-06):
- `tools/test.ps1`: 22 scripts, 191 tests, 1,827 asserts, all pass. The four new save scripts add 50 tests. `user://` is left empty afterwards.
- Round trip (`tests/integration/test_save.gd`): a fresh counter world, a fresh `SimWorld.create_default` world, and a counter world after 5,000 ticks with commands plus one still-queued command (hash 3201540445867267443) all load with an equal `state_hash`. The 5,000-tick pair then runs 2,000 more ticks with the same commands and still matches.
- Migration: `tests/fixtures/saves/schema_1/` is a frozen save in which the counter's `value` is stored as `count`. Through the test-only `DummySaveMigration` (1 → 2, renames it back) it loads at schema 2 with the hash of the world it was made from (-8905388533837115499). Without the step the value is lost, which proves the step ran.
- Interrupted saves: `SaveStore.crash_at` stops a save at each of the 4 points (`writing`, `staged`, `swapping`, `swapped`) and leaves the disk as a killed process would. A fresh store over the same folder then loads the previous save (or the new one once the commit rename happened), never a mix, tidies `.tmp`/`.old`, and saves normally again.
- Warnings: every M0-04 file is clean with a root `override.cfg` raising all GDScript warnings to errors (only the 9 known ones in M0-01's `test_project_settings.gd` remain). The override was removed.
- Real window: a scratch run saved through `SaveManager` with the main scene up, giving a 320 × 180 `thumb.png` of the stub island (checked by eye). `world.json.gz` opens with plain `gzip -dc`.

Notes for next agent:
- **What exists.**
  - `src/core/save/` (pure): `SaveFormat` (`CURRENT_SCHEMA = 1`, file names, `build_meta`), `SaveDocument` (world ⇄ JSON text), `SaveMigration` (abstract step), `SaveMigrator` (chains steps), `migrations/` (empty: schema 1 is the first).
  - `src/app/save_store.gd`: `SaveStore`, the slots on disk. Atomic writes, recovery, listing, rotation.
  - `src/app/save_manager.gd`: the `SaveManager` autoload (after `ShotCapture` in `project.godot`).
  - Tests: `tests/sim/test_save_{document,migrator}.gd`, `tests/integration/test_save{,_manager}.gd`, `tests/support/save_test_support.gd` (unique `user://test_saves/...` folders, counter world factory), `tests/support/save_migrations/dummy_save_migration.gd`, `tests/fixtures/saves/schema_1/`.
- **SaveManager API.** Every call returns an `Error`; `SaveManager.store.last_error` holds a sentence for the player.
  - `save_slot(name)`: manual save. Names are 1–40 chars of `a-z 0-9 _ -`; `autosave_*` is reserved.
  - `autosave(reason: String)`: writes the next of `autosave_1..3` (an empty one, else the oldest). Returns `ERR_SKIP` when the world hasn't changed since the last save or load (same world, same tick, same queued-command count), `ERR_UNAVAILABLE` when autosaves are off.
  - `load_slot(name)`: reads, migrates, builds the world and calls `SimDriver.set_world`. On failure the running world stays. `load_latest()`: newest save that loads, falling back to older ones ("Continue").
  - `list_slots()` (metas, newest first, plus `slot` and `thumbnail_path`), `latest_slot()`, `has_slot()`, `delete_slot()`, `has_unsaved_changes()`, `seconds_until_autosave()`, `playtime_sec`.
  - Signals: `saved(slot, meta)`, `save_failed(slot, message)`, `loaded(slot, meta)`, `load_failed(slot, message)`. `loaded`'s meta carries `saved_at_utc` for offline catch-up (M4, TECH §7).
  - Autosave triggers built in: every 300 real seconds (`autosave_interval_sec`) and on `NOTIFICATION_WM_CLOSE_REQUEST` (reason `quit`). Any successful save restarts the 5-minute timer.
  - **For M0-07:** wire the debounced focus-loss signal with `FocusManager.<signal>.connect(SaveManager.autosave.bind("focus_lost"))` (drop the `bind` if the signal already passes a reason String). Nothing is wired yet, as agreed.
  - Nothing loads a save at startup yet: `SimDriver` still makes a fresh world. The boot or menu flow (M0-08 / M1) should call `load_latest()`.
- **Adding a migration.** Before changing the shape of anything `to_dict()` / `save_state()` writes: (1) copy a save made by the current build into `tests/fixtures/saves/schema_<N>/`; (2) bump `SaveFormat.CURRENT_SCHEMA` to N+1; (3) add `src/core/save/migrations/m<N+1 as 4 digits>.gd` with a `class_name` extending `SaveMigration`, `from_schema()` returning N and `migrate(data) -> String` rewriting the plain JSON dict in place ("" = OK). It is found automatically; the migrator writes the new schema number itself. `test_the_game_migrator_is_complete` fails if a step is missing, and `test_every_fixture_schema_loads_with_the_game_migrator` loads every fixture.
- **Making system state saveable.** Nothing to register: `save_state()` and `load_state()` on the system (M0-02 contract) are the whole job. Return JSON-safe data only; write 64-bit values as decimal strings; read everything back through `DataRead` (numbers come back as floats). Floats round-trip exactly and dictionary key order is kept (keys are not sorted), but prefer arrays for ordered data. Add a round-trip test like `test_round_trip_after_5000_ticks_with_commands` that also runs both worlds on afterwards.
- **Gotchas.**
  - `FileAccess.open_compressed` does **not** write gzip: it writes Godot's own block container (starts with `GCPF`). The store writes real gzip (`PackedByteArray.compress(COMPRESSION_GZIP)`) and reads both.
  - `JSON.stringify` defaults lose float precision (15 digits) and sort keys. `SaveDocument.to_json()` passes `sort_keys = false, full_precision = true`.
  - Directory renames onto an existing directory fail on Windows, and file renames replace. The swap therefore moves the old slot aside first; renames are retried 5 × 40 ms in case antivirus briefly holds a new file.
  - `PackedByteArray.decompress_dynamic` logs an engine error ("Decompression failed.") on a cut gzip stream. The store still returns a clean error; tests must `assert_engine_error` it.
  - The atomic swap survives a killed process, not a power cut: Godot can't fsync.
  - `user://` is shared. Tests must use `SaveTestSupport.unique_root()` and `remove_root()`. The `SaveManager` autoload turns autosaves and thumbnails off in headless runs (tests, balance runs) and with `--no-autosave`, so it never writes into the player's saves there.
  - Saving is synchronous on the main thread between ticks (about 10–40 ms for tiny worlds). If M0-07 moves stepping to a thread, `world.to_dict()` must run under its lock.
  - The schema 1 fixture and `DummySaveMigration` use the test-only `CounterSystem`. When that is deleted, rebase both on a real system.
- **Decisions** (small gaps, decided here).
  - **Dummy migration is test-only.** Production stays at schema 1 with no migration steps, so shipped saves never carry a fake bump. The migrator takes its step list and target schema as arguments; the test builds one with `DummySaveMigration` and target 2. The same folder-based discovery the game uses finds the dummy under `tests/support/save_migrations/` (tested).
  - **Atomic at the slot level, not per file.** The whole slot folder is staged and swapped, so `world.json.gz`, `meta.json` and `thumb.png` always match. Every staged file is read back and compared before the swap.
  - **Real gzip** instead of `open_compressed`, so `.json.gz` is honest and saves open with any tool (TECH §8 names `open_compressed`; see the report).
  - **meta.json** holds `schema`, `game_version`, `slot`, `reason`, `saved_at_utc` (float Unix seconds), `playtime_sec`, `tick`, `day`, `time`, `coins` and `stars` (null until those systems exist) and `thumbnail` (`"thumb.png"` or null).
  - **Autosaves are skipped when nothing changed** and are also made on window close. Playtime counts real seconds with a world loaded (paused included), resets on a new world and comes back from `meta.json` on load.

---

### M0-05 · Grid and placement model (sim)
Status: done · Branch: task/M0-05-grid-model · Workstream: CORE · Depends on: M0-02, M0-03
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
- [x] Tests:
  - placing on invalid terrain is rejected
  - overlaps are rejected unless the layers allow them
  - rotation changes the footprint correctly
  - removing a structure frees its tiles
  - an unowned plot is rejected
  - the cost is deducted
- [x] The map generator produces the same map every time, and it includes the starting structures.

Evidence (2026-12-06):
- `tools/test.ps1`: 31 scripts, 273 tests, 2,445 asserts, all pass. M0-05 adds 5 scripts and 43 tests.
- `tests/sim/test_placement_commands.gd` covers each acceptance bullet through real ticks:
  - **Invalid terrain:** shallow, rock and road are rejected, and so is a sea intake on land.
  - **Overlaps:** two structures on one layer are rejected. A pipe may run under a field (both allow it). A pump on a field, or a pipe under a tank, is rejected. If only one side allows stacking, it is still rejected.
  - **Rotation:** a 2 × 1 station becomes 1 × 2 after a quarter turn, and the rotation decides whether it fits.
  - **Removal:** removing frees the tiles; a removed area keeps the pipe under it; a facade linked to an interior can't be removed.
  - **Unowned land:** an unowned plot, or a footprint straddling one, is rejected. After `BuyLandPlot` it can be built on. Land plot rules are tested too.
  - **Cost:** deducted for the tank (4,000), the pipe (20) and land (5,000), and per tile for a priced plot. Too few coins is rejected and changes nothing.
  - **Command logs:** every command survives a JSON round trip.
- `tests/sim/test_new_game.gd`:
  - Same seed gives the same hash. Another seed gives a byte-identical farm map.
  - `build_map` reports no problems, and every starting structure stands on owned land.
  - The start is 1 round tank, 6 pipes in a straight run from the tank to the shallows (and the sea intake validates there), 1 well pump, a 6 × 6 field, the shack facade with `interior_map_id = &"shack"`, 20,000 coins and 4 owned plots forming 32–95 × 96–159.
  - The GDD §7 zones check out: coast in the start area, a rocky hills zone, clear lowlands, town streets, and the shack at the town edge.
- `tests/integration/test_save_maps.gd`:
  - A world with **two maps** (an outdoor 16 × 16 map plus an interior 8 × 6 room with floor and wall) round trips through `SaveStore` with an equal hash. Both worlds then run 50 more ticks with the same commands on both maps, and the hashes still match.
  - A new-game world also round trips.
  - Worlds without maps write no `maps` key, so M0-04's `FIXTURE_HASH` is unchanged.
- `tests/sim/test_world_grid.gd` covers the rotation helpers, plots, interior ownership, occupancy and the terrain run-length save form. `tests/data/test_content_grid.gd` covers the CONTENT §4 numbers, placement fields, 9 broken `map.json` cases (each with one clear line) and the machine/building id collision.
- Screenshots (opened and checked): `out/screens/m0-05_grid.png` is the default boot view of the real farm grid. `m0-05_grid_wide.png` (`--cam-size=60 --cam-focus=96,128`) shows the coast, roads, town grid and boulders. `m0-05_ghost_valid.png` (`--cam-focus=52,106 --cursor=center --ghost`) shows a green 3 × 3 tank ghost on free owned land. `m0-05_ghost_invalid.png` (`--cam-focus=43,117 ...`) shows it red over the starting tank's tiles: structures aren't drawn yet, so this proves the dry run reads the real grid.
- Warnings lint: I ran every GDScript warning at 2 through a temporary root `override.cfg`. None of this task's files warn. The remaining hits are pre-existing ones in M0-09's view and style-lab files, M0-01's `test_project_settings.gd` and M0-02's `counter_add_command.gd`. I removed the override afterwards.

Notes for next agent:
- **Revised mid-task for the two-map design (D4, 2026-12-06).** `world.maps` holds one `WorldGrid` per map: `&"farm"` (`outdoor`, with land plots) and, from M1-09, one `interior` map per restaurant (`floor` and `wall` terrain, no plots). Every command carries a map id. The starting state builds the farm only. The shack is a closed facade on the farm that links its future interior map. The cutaway "shack lot" idea was dropped.
- **What exists.**
  - `src/sim/world/`:
    - `WorldGrid`, `PlacedStructure`
    - `Placement` (shared checks plus `build`)
    - `PlaceStructureCommand`, `RemoveStructureCommand`, `PaintAreaCommand`, `BuyLandPlotCommand`
    - `NewGame` (the starting-map builder)
  - `src/sim/economy/wallet_system.gd`: `WalletSystem`, a placeholder for coins.
  - `src/core/content/`:
    - `defs/placeable_def.gd`: the new base of `MachineDef` and `BuildingDef`.
    - `defs/placement_spec.gd`, `defs/map_def.gd`, `defs/map_placement.gd`, `map_content_checks.gd`.
  - `data/map.json`: a new content table, `maps`. `data/buildings.json` gains 9 entries.
  - `src/view/terrain/world_grid_terrain_source.gd`.
- **Grid API** (`world.map(&"farm")` returns a `WorldGrid`).
  - **Tiles:** `size`, `kind`, `plot_size`, `in_bounds(x, y)`, `contains_rect(r)`, `terrain_at` / `set_terrain` (`WorldGrid.Terrain`: SEA, SHALLOW, SAND, LAND, ROCK, ROAD, FLOOR, WALL; append only), `occupant(WorldGrid.Layer.X, x, y)` (GROUND, BUILDING, PIPE, BELT; 0 means free).
  - **Plots:** `has_plots`, `plot_grid_size`, `plot_of`, `plot_rect`, `is_plot_owned` / `set_plot_owned`, `owned_plots`, `is_tile_owned`. On interiors `is_tile_owned` is true everywhere; that is the hook for M1-09's room bounds and expansion. `borders_owned_plot`.
  - **Structures:** `structure(id)`, `structures()` (by id), `structures_of(def)`, `structure_count`. `add_structure` and `remove_structure` do no validation.
  - **Rotation:** `WorldGrid.rotated_size(size, r)`, `footprint_rect(origin, size, r)`, `rotate_offset(local, size, r)`. `r` is quarter turns clockwise seen from above, so east turns into south. Use `rotate_offset` for machine ports.
  - **World:** `world.maps`, `world.map(id)`, `world.add_map(grid)`, `world.map_ids()` (sorted).
- **PlacedStructure** fields: `id` (an entity whose kind is the definition id), `def_id`, `origin`, `size` (already rotated; for an area, the painted rect), `rotation`, `layer`, `interior_map_id`. A painted area is **one structure** covering its rect, so M1-03 keys per-tile crop state by that entity id.
- **Commands** (all apply through `SimDriver.push_command`, all take a map id first):
  - `PlaceStructureCommand.new(map, def, origin, rotation)`. `origin` is the min corner of the **rotated** footprint, the same convention as `TileCursor.ghost_origin`. `placed_id` holds the new id after apply. `footprint(world)` gives the covered rect.
  - `RemoveStructureCommand.new(map, id)`. No refund yet. A structure with an `interior_map_id` can't be removed.
  - `PaintAreaCommand.new(map, def, rect)`, for paintable defs only (`kind: plot`). Cost is per tile; the cap is 4,096 tiles.
  - `BuyLandPlotCommand.new(map, plot)`: the plot must border an owned plot, and it costs `balance.land_plot_price`.
  - Check order and messages: unknown map, then for sale and unlocked (anything that isn't `"start"` is "not unlocked yet" until M3), then bounds, terrain, ownership, overlap, then coins. See `Placement`.
  - Events: `structure_placed` (data: map, def, origin, size, rotation), `structure_removed` (map, def), `land_plot_bought` (map, plot), `coins_changed` (delta, balance, reason).
  - Views dry-run `validate(world)`. `WorldView._can_place` does this for `DEMO_DEF = &"round_tank"`.
- **Placement data** (any machine or building entry; see `PlacementSpec`):
  - `"layer"` defaults to `building`; plots default to `ground` and pipes to `pipe`.
  - `"terrain"` defaults to land, sand and floor.
  - `"stacks_with"` lists layers and defaults to none. Two structures on different layers may share a tile only when **both** list the other's layer. The same layer never shares.
  - `content.placeable(id)` looks in machines, then buildings. Their ids must not collide (validated).
- **Map format** (`data/map.json`, `MapDef`): an array of maps with `id`, `name`, `kind`, `size`, `plot_size` (0 for interiors), `start`, `start_focus`, `legend` (one ASCII character per terrain name), `zones` ({id, rect}), `start_owned_plots`, `start_structures` ({def, at, rotation, interior_map}), `start_areas` ({def, rect}), and `rows`.
  - `rows` has one string per row, north to south, one character per tile, west to east: `~` sea, `-` shallow, `:` sand, `.` land, `^` rock, `#` road. The rows are hand-editable (I drew them once with a throwaway script and didn't commit it).
  - Errors name the row and the character. Starting structures are checked for definition, shape and bounds at load, and for terrain, ownership and overlap by `NewGame.build_map` (a test keeps that at zero problems).
  - Farm layout: sea to the west with a bay in the south-west, owned plots x 1–2 and y 3–4, the farmyard road along y 132, lowlands east (no rocks), rocky hills north-east, the town south (streets at y 156, 184 and 212).
  - Starting structures: tank at 42,116; pipes on 36–41 × 117 (the sea intake site is the shallow tile 35,117); well at 66,126; field at 68,124 (6 × 6); shack facade at 78,150 (6 × 5), facing the town's north street.
- **New game.** `NewGame.create_world(seed[, content])` = `SimWorld.create_default` + starting coins + every `start: true` map. `SimDriver` now starts with it (a one-line change). **M0-08 scenarios should start from `NewGame.create_world`.** `create_default` stays a blank world with no maps. Starting structures push no surviving events, so systems that track structures (M1-01 tanks, M1-03 plots) must also read `grid.structures_of(...)` on their first tick and after a load.
- **Coins placeholder (M1-12 replaces it).** `WalletSystem` (system id `wallet`, ECONOMY slot) holds only `coins`. It is set from `balance.starting_coins` by `NewGame` and saved like any system. Use the statics: `WalletSystem.balance(world)`, `can_afford`, `spend(world, n, reason)`, `add`. Only `Placement.check_cost` and the three paying commands call it. Coins never go negative here. `meta.json`'s `coins` is still null: `SaveFormat.build_meta` can read `WalletSystem.balance` once M1-12 settles the API.
- **Save.** `SimWorld.to_dict()` adds `"maps": [grid.to_dict()...]` (sorted by id) **only when the world has maps**. That keeps bare worlds' hashes, and M0-04's schema 1 fixture, unchanged, so no migration was needed. A map saves terrain as run-length pairs `[value, count, ...]`, owned plot indices and its structures. Occupancy is rebuilt on load.
- **View.** `WorldGridTerrainSource.new(world, map_id)` reads the grid live. FLOOR draws as land and WALL as rock until M1-09 adds view kinds. `WorldView` shows `SimDriver.world`'s farm and rebuilds on `world_changed`. With no farm it falls back to the stub island. The camera starts at the map's `start_focus` (64,124). `TileCursor.demo_footprint` is new, so the B and `--ghost` ghost uses the demo definition's size. **Structures aren't drawn yet:** M1-02, M1-04 and M1-09 draw them from `grid.structures()`. Picking still ignores heights (the map has none, see Decisions).
- **Decisions** (small gaps, decided here).
  - **Sizes CONTENT doesn't give** come from the G1 style frame: round tank 3 × 3, well pump 1 × 1, shack 6 × 5. The sea intake is 1 × 1 and unlocked at start.
  - **Free plots.** Field and paddy painting is free (`cost: 0` per tile), because CONTENT has no plot price.
  - **Land price placeholder.** `balance.land_plot_price` is 5,000, a placeholder; CONTENT has no land price.
  - **Storage shelf and cold storage** are added without a price, so they aren't buildable until M1-05 adds size, price and capacity.
  - **The export dock (CONTENT §13) is not placed.** Its definition belongs to M1-17, which should add it to `start_structures` near the shack.
  - **No height map.** The card said "height and terrain map", but nothing in the sim uses heights and the view picks at y = 0. Add a `heights` field to `MapDef` if hills ever need it.
  - **Placeables share a base class.** `MachineDef` and `BuildingDef` now share `PlaceableDef` (name, category, size, cost, running cost, unlock, placement). `BuildingDef` gains the kinds container, water_source, pipe, plot and restaurant, plus `volume_m3`, `draw_lpm`, `supply_lpm`, `water` and `temp_c` (CONTENT §4).
- **Gotchas.**
  - Each `NewGame.create_world` builds the full 256 × 256 farm (65,536 tiles). Use `GridTestSupport.small_world()` (16 × 16) in tests unless you need the real map.
  - `ContentEntryReader.opt_size` takes a `max_side` (default 64). New readers: `int_list` and `string_list`.
  - Tests that add a map to a bare `SimWorld.new` world change its hash. Only `create_default` worlds have a wallet, and a bare world treats every cost above 0 as unaffordable.

---

### M0-06 · Isometric camera and grid view shell
Status: done · Branch: task/M0-06-iso-camera · Workstream: VIEW · Depends on: M0-01 (uses stubs until M0-05 is done)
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
- [x] A screenshot of the `empty` scenario shows the island terrain at the default zoom. The agent checks it against ART §2. (No scenario loader exists until M0-08, so this is the default boot view: `out/screens/empty_default.png`. Checked against ART §2: −30° pitch gives 2:1 tile diamonds, sea fills the background on the coast side, no horizon even at size 60.)
- [x] After rotating, picking still returns the correct tile, covered by a unit test of the picking math. (`tests/view/test_iso_math.gd`, all 4 rotations against hand-worked tiles, plus `test_iso_camera.gd` after real tweened rotations and against the engine's own `Camera3D` rays.)

Notes for next agent:
- **What exists.**
  - `src/view/camera/`: `IsoCamera` (the node) and `IsoMath` (pure static maths: camera transform, ortho rays, ground-plane hit, tile lookup, drag delta, footprint rotation).
  - `src/view/terrain/`: `TerrainSource` (abstract), `StubTerrainSource` (the placeholder island), `TerrainView` and `TerrainChunk` (32 × 32 chunks, one `MultiMeshInstance3D` per kind per chunk, dirty-chunk rebuilds), `PlaceholderTiles` (beveled tile meshes and ART §3 colours) and `TileNoise`.
  - `src/view/cursor/tile_cursor.gd`: the hover frame and the green/red placement ghost.
  - `src/view/world_view.tscn`: terrain, camera, cursor, plus a **placeholder** sun, ambient light and ocean plane. `src/app/main.tscn` instances it. M0-09 owns the final look, so replace the light rig and `PlaceholderTiles` freely.
  - `src/debug/shot_capture.gd` (autoload `ShotCapture`) and `src/debug/user_args.gd` (`UserArgs`).
- **Plugging in the real WorldGrid (M0-05).**
  - Write a small adapter, `WorldGridTerrainSource extends TerrainSource`, that implements `get_size()` and `get_terrain(x, y)` and maps the grid's terrain values to `TerrainSource.Kind` (SEA, SHALLOW, SAND, LAND, ROCK, ROAD). Then call `WorldView.set_terrain_source(adapter)` instead of using the stub.
  - Kind values index lookup tables: append new kinds at the end, never reorder.
  - When the sim changes terrain (clearing rocks, digging), call `TerrainView.mark_tile_dirty(x, y)` from the event handler. Only that tile's chunk rebuilds, on the next frame.
  - Replace `WorldView._stub_can_place` with a callable that dry-runs `PlaceStructure` validation. `TileCursor.validity_check` takes `func(origin: Vector2i, size: Vector2i) -> bool`, where `size` is already rotated.
  - Picking is a ray against the plane y = 0 and ignores tile heights. If M0-05 adds real heights for the hills, pick against the heightfield.
- **Screenshots.** `tools/run.ps1 -Shot out/screens/x.png [-ShotDelayFrames 60] [--cam-yaw-step=1 ...]`, or the raw form `godot --path . -- --shot=<path> [--shot-delay-frames=N] [--quit]`. A relative path is relative to the project folder. It needs a real window, not `--headless`. With `--quit` it exits 1 if saving fails.
- **Interim debug args** (read by `WorldView`): `--cam-focus=X,Z`, `--cam-yaw-step=N`, `--cam-size=S`, `--cursor=center` (pick at the screen centre instead of the mouse), `--ghost`. M0-08/M0-10 should replace them with scenario camera presets. `IsoCamera.snap_to(focus_xz, step, size)` is the preset hook.
- **Input actions** (`project.godot [input]`):
  - camera: `cam_pan_up/down/left/right`, `cam_pan_drag`, `cam_zoom_in/out`, `cam_rotate_ccw` (Q), `cam_rotate_cw` (E). "cw" means the camera orbits clockwise seen from above, so the world appears to turn counter-clockwise.
  - speed: `speed_pause`, `speed_1x`, `speed_2x`, `speed_4x`.
  - tools: `build_menu`, `place_primary`, `place_rotate`, `place_keep_tool` (Shift), `place_cancel` (Esc, right mouse; not in GDD §16, added as the obvious cancel), `remove_tool`, `overlay_cycle`, `watch_mode`, `area_copy`, `area_paste`.
  - Movement keys use physical keycodes (layout-independent). Mnemonic keys (B, R, X, F, Tab, Ctrl+C/V) use keycodes.
  - Until the M1 build menu exists, B toggles a demo 2 × 3 ghost. Swap that for `TileCursor.begin_placement(footprint)` / `end_placement()`.
- **Gotchas.**
  - Godot 4.7 tags real events with device 16 (keyboard) or 32 (mouse). Keep action events at device -1 (all devices), as the editor writes them.
  - `powershell -File tools/run.ps1 ... -- --x` fails: PowerShell rejects a bare `--`. Pass game args as plain `--x=y` tokens after the named parameters. In a PowerShell session `a,b` turns into `a b`, so `UserArgs.parse_vector2` accepts both.
  - Free replaced nodes with `free()`, not `queue_free()`, when nothing else holds them. Otherwise GUT reports orphans.
  - Headless runs don't print warnings. I linted every new file with a temporary root `override.cfg` that promotes all warnings to errors, plus `--check-only -s`. M0-01's `test_project_settings.gd` has one existing `unsafe_call_argument` warning that shows up that way.
  - The headless dummy renderer does keep MultiMesh buffers, so `test_terrain_view.gd` checks instance positions for real.

---

### M0-07 · Background runtime spike (FocusManager)
Status: done · Branch: task/M0-07-background-spike · Workstream: VIEW · Depends on: M0-02
Read: TECH §6 · GDD §4

Build:
- `FocusManager` autoload with the ACTIVE, UNFOCUSED and MINIMIZED states. WATCH is just a stub for now.
- Hook the focus notifications and detect minimizing.
- Apply the fps cap and toggle the render loop.
- Autosave on focus loss (debounced 60 s).
- **Measure:** game-time drift over 10 real minutes in each state, plus CPU and GPU use per state (Task Manager or `Get-Counter`). If `_process` stops while minimized, implement the threaded SimDriver fallback described in TECH §6.
- Write the findings into TECH §6 as a dated "Measured" subsection.

Acceptance:
- [x] Game-time drift ≤ 1% after 10 minutes minimized and after 10 minutes unfocused. Minimized: +0.0012% (met). UNFOCUSED policy: −0.0083%, but measured as `forced-unfocused`, because the screen was locked (see Evidence). Left unticked until a real 10-minute `-Mode unfocused` run is done. **Confirmed 2026-12-07 by the orchestrator with the screen unlocked:** `tools/bg_probe.ps1 -Mode unfocused -Seconds 600` with a real focus holder in front (304 of 304 samples): drift −0.0222% (5999 / 6000.3 ticks), 0 dropped, 20 fps, full fps 0.26 s after focus returned. PASS.
- [x] Measured CPU use is within the TECH §6 budgets, or the gap is documented with a plan. CPU is far inside both budgets. The UNFOCUSED GPU is borderline (10.2% against ≤ 10%), and occlusion and a locked screen keep ACTIVE cost. Both gaps have a plan in TECH §6.1.
- [x] Focus returning restores full fps within 1 s. 0.26 s after a restore from minimized; 0.25 s from the UNFOCUSED cap.

Evidence (2026-12-06, TECH §6.1 has the method):
- `tools/test.ps1`: all pass (+20 tests in `tests/integration/test_focus_policy.gd` and `test_focus_manager.gd`). Every new file is clean under a temporary all-warnings-as-errors `override.cfg` (with `return_value_discarded` left off, as the project sets it).
- 10-minute runs, `tools/bg_probe.ps1 -Mode <m> -Seconds 600`, Ryzen 5 3600 (12 threads), RTX 3080, 180 Hz:

  | Mode | Drift | fps (process / drawn) | CPU % of all 12 threads | GPU 3D avg / max |
  |---|---|---|---|---|
  | active (baseline) | −0.0000% | 180 / 180 | 1.32% | 18.2% / 45% |
  | forced-unfocused | −0.0083% | 20 / 20 | 0.49% | 10.2% / 90% |
  | minimized | +0.0012% | 10 / 0 | 0.05% | 0.0% / 0% |

- **`_process` keeps running while minimized**, so there is no threaded fallback (decision below).
- **Locked session.** The Windows session was locked (`LockApp` in the foreground) for every long run, so no process could take focus. My focus-holder window was refused, and `-Mode unfocused` failed with "state UNFOCUSED never came" (exit 2).
  - The real focus-out notification path was observed in the minimized runs: `ACTIVE -> UNFOCUSED (focus_out)` and `autosave requested (focus_lost)`. Restoring brought `focus_in` / ACTIVE back.
  - **Still to do, with the screen unlocked:** `tools/bg_probe.ps1 -Mode unfocused -Seconds 600`, plus a short `-Mode covered` run.

Notes for next agent:
- **What exists.**
  - `src/app/focus_policy.gd` (`FocusPolicy`, pure): `State` enum `{ACTIVE, UNFOCUSED, MINIMIZED, WATCH}`, `decide(focused, minimized, watch)`, and per state `fps_cap()`, `renders()`, `is_background()`, `max_ticks_per_frame()`, `max_backlog_ticks()`, `state_name()`.
  - `src/app/autosave_throttle.gd` (`AutosaveThrottle`, pure, 60 s).
  - `src/app/focus_manager.gd`: the `FocusManager` autoload, registered after `ShotCapture`.
  - `src/debug/bg_probe.gd` (`BgProbe`) and `tools/bg_probe.ps1`.
- **FocusManager API.**
  - `state`; `state_changed(new_state: FocusPolicy.State, old_state: FocusPolicy.State)`.
  - `autosave_requested(reason: String)`, where the reason is `"focus_lost"` or `"minimized"` (`REASON_*` constants). It fires at most once per 60 s, immediately on the first loss. **Not wired yet:** connect it to `SaveManager.autosave(reason)` (M0-04).
  - `is_rendering()` is false while minimized. Views can skip cosmetic work then, but must still consume sim events.
  - `is_background()`, `is_focused()`, `is_minimized()`, `seconds_in_state()`.
  - `request_attention()` flashes the taskbar when not ACTIVE.
  - `set_watch_mode(bool)` is the WATCH stub: a 30 fps cap and nothing else.
  - `policy.*` holds the settings, then call `reapply()`.
  - Test and debug hooks: `set_focused(bool)`, `set_minimized(bool)`, `force_state(s)`, `clear_forced_state()`.
- **How it decides.**
  - Focus comes from `NOTIFICATION_APPLICATION_FOCUS_IN/OUT`, plus a per-frame `DisplayServer.window_is_focused()` backup poll. Minimizing comes from a per-frame `window_get_mode()` poll; there is no notification for it.
  - Minimized wins over watch, and watch wins over focus.
  - Each state change prints one `[focus] A -> B (reason)` line.
- **What each state applies.** `Engine.max_fps` (ACTIVE keeps the project's value, 0; UNFOCUSED 20; MINIMIZED 10; WATCH 30), `RenderingServer.render_loop_enabled` (off only when MINIMIZED), and the SimDriver tick budget:
  - ACTIVE keeps 8 ticks/frame and a backlog of 8 (TECH §3.6).
  - Every other state catches up a 2 s stall at 4× (backlog 80 ticks), and raises ticks/frame when a low fps cap needs it.
  - It writes `SimDriver.stepper` fields only; `sim_driver.gd` is unchanged.
- **Headless runs** (tests, balance) never touch the engine (`engine_control == false`) and stay ACTIVE.
- **Probe usage.** `tools/bg_probe.ps1 -Mode active|unfocused|covered|minimized|forced-unfocused -Seconds 600 [-GameArgs '--sim-speed=4']` writes `out/bg_probe/<stamp>_<mode>.{log,csv,md}`. The raw game form is `-- --bg-probe=<s> --bg-mode=<m>`. M4-04 can reuse it for the real-content re-measure.
- **Decisions.**
  - **No threaded SimDriver.** Minimized keeps `_process` at the 10 fps cap with exact time.
  - The MINIMIZED loop is capped at 10 fps, because otherwise the engine spins at about 145 Hz (its 6.9 ms low-processor sleep).
  - Autosave fires on the leading edge (save the moment the player looks away), not trailing.
  - WATCH has no key binding yet; `watch_mode` is left for M4.
- **Gotchas.**
  - The harness launches the GUI exe (not `_console.exe`, which is a wrapper with a child process), so the PID is the game. It reads `--log-file` live; Godot flushes it per line.
  - Windows' foreground lock refuses `SetForegroundWindow` from a background script. A newly started process may activate its first window, so the focus holder is a separate PowerShell process. When the session is locked nothing can take focus.
  - Godot doesn't know about occlusion, or a locked screen: it rendered 180 fps behind the lock screen. A window started while the session was locked can report itself focused. A suggested M4-04 idle rule is in TECH §6.1 (not built: it changes the TECH §6 state table).
  - TECH §6 says "M0-08 is a spike" and "Measured in M0-08". It means M0-07.

---

### M0-08 · Scenario format and runner
Status: done · Branch: task/M0-08-scenarios · Workstream: CORE · Depends on: M0-02, M0-05
Read: TECH §10

Build:
- `scenarios/<name>.json` loader: seed, commands, `advance_minutes`, camera presets, time of day.
- Command-line argument parsing in a `src/app/boot.gd`: `--scenario`, `--camera`, `--time`, `--shot`, `--quit`, `--headless-run=<days>`.
- `tools/balance.ps1` skeleton: a headless run that writes per-hour CSV rows from a metrics provider. It has few metrics for now; later tasks register more.
- Create the `empty` and `style_frame` scenarios. `style_frame` uses placeholder structures until M0-09.
- Orchestrator note (M0-05): scenarios start from `NewGame.create_world(seed)` (both start maps, coins), not `SimWorld.create_default`. Systems that track structures must read the grid on their first tick and after a load, since starting structures emit no events.

Acceptance:
- [x] `tools/balance.ps1 -Scenario empty -Days 1` writes a CSV with 24 rows and a markdown summary.
- [x] A scenario loaded twice produces an identical `state_hash`.

Evidence (2026-12-06):
- `tools/test.ps1` after merging main: 39 scripts, 333 tests, 2,998 asserts, all pass. M0-08 adds 5 scripts and 31 tests: `tests/sim/test_scenario_loader.gd`, `tests/integration/test_{scenarios,balance_run,boot_args}.gd`, `tests/view/test_structure_placeholders.gd`.
- Balance: `tools/balance.ps1 -Scenario empty -Days 1` printed `PASS: 24 rows` and wrote `out/balance/empty_<stamp>.csv` (header + 24 rows, `1,500,1,7,20000` to `24,12000,2,6,20000`) and `.md`. 12,000 ticks step in 0.03 to 0.04 s; the whole run takes about 1.2 s with engine start.
- Determinism (`test_scenarios.gd`): `empty` and `style_frame` each built twice give equal `state_hash`, still equal after 600 more ticks; a different seed differs. The same balance run twice gives the same CSV and final hash (`test_balance_run.gd`).
- Loader errors: 25 broken scenario texts each give exactly one line naming the file and field (bad JSON with line number, not an object, unknown key, missing/bad seed, bad time, bad advance_minutes, commands not a list, entry not an object, missing type, unknown command type (lists the known ones), unknown entry key, args not an object, unknown argument (lists the expected ones), each camera preset field, unknown default_camera), plus a missing file. A rejected command at run time gives one line: `rej.json: commands[2] (place_structure): rejected: Unknown map "shack"`.
- Boot: `tools/run.ps1 -Scenario style_frame -QuitAfter 300` exits 0 and logs `[boot] scenario 'style_frame': seed 20261206, 7 command(s), now day 1 17:30 (tick 1)`. Headless checks: `--scenario=nope --quit` and `--camera=bogus --quit` exit 1 with one clear line; `--time=08:15 --quit` exits 0; a bad `--headless-run=x` exits 1.
- Screenshots (opened and checked): `out/screens/m0-08_style_frame_default.png`, `_tank.png`, `_overview.png` (`tools/run.ps1 -Scenario style_frame -Shot ... --camera=<preset>`). They show the farm terrain framed by each preset with the placeholder boxes: both teal tanks, the fillet station, the pipe run ending at the sea intake in the shallows, the paddy beside the red well pump, the brown field, and (overview) the shack facade by the road. These are placeholder boxes, not art; the ART check is limited to camera framing (ART §2: -30 deg pitch, sea on the coast side, no horizon).
- Warnings lint: every M0-08 file is clean under a temporary root `override.cfg` raising every GDScript warning to error (`StructurePlaceholders` was checked through a copy without its `Palette`/autoload references, because the existing `palette.gd` warnings stop its dependents from compiling). Remaining hits are pre-existing: `palette.gd`, `fish_school.gd`, `style_lab_terrain.gd`, `style_frame*.gd`, `time_of_day_rig.gd`, `test_project_settings.gd`. The override was removed.

Notes for next agent:
- **What exists.**
  - `src/core/scenario/` (pure): `Scenario` (data + `to_dict()`), `ScenarioCamera` (one preset), `ScenarioLoader` (file/text to `Scenario`, all errors collected), `ScenarioRun` (builds the world).
  - `src/app/boot_args.gd` (`BootArgs`, pure parsing) and `src/app/boot.gd`, the `Boot` autoload, registered **last** in `project.godot` so SimDriver and SaveManager are ready and the main scene isn't built yet.
  - `src/debug/metrics/`: `MetricSource` (abstract), `MetricsRegistry`, `CoreMetrics`. `src/debug/balance/balance_run.gd` (`BalanceRun`). `tools/balance.ps1`.
  - `src/view/structures/structure_placeholders.gd` (`StructurePlaceholders`, node `Structures` in `world_view.tscn`): **placeholder** flat-coloured boxes for every farm structure, so scenarios show up in screenshots. Delete it once M1-02/M1-04/M1-09 draw the real structures.
  - `scenarios/empty.json` (new-game start, seed 1) and `scenarios/style_frame.json` (seed 20261206, 17:30; adds a sea intake at the end of the starting pipe run, a second tank plus pipe, a 3 x 2 paddy piped to the well, a fillet station; presets `default`, `overview`, `tank`, `rotated`).
- **Scenario format** (doc on `Scenario`): `{"description", "seed", "time": "HH:MM", "commands": [{"type", "args"}], "advance_minutes", "camera_presets": {name: {"map", "focus": [x, z], "yaw_step", "size"}}, "default_camera"}`. Only `seed` is required; `_`-keys are comments (also inside command entries). Commands are the normal command-log form (`SimCommand.to_dict()`), so every command carries its map id in `args` (D4). Run order: `NewGame.create_world(seed)`, clock jumps to `time`, all commands pushed and applied on one tick (tick 0), then `advance_minutes` simulated tick by tick. Use `scenario.make_commands()` for fresh command objects each run.
- **Boot args** (doc on `BootArgs`): `--scenario=<name|path.json>`, `--camera=<preset>` (default: the scenario's `default_camera`), `--time=HH:MM` (after setup the clock moves forward to that time, like the console's `time`; no jump if it already reads that minute), `--shot`/`--shot-delay-frames` (still read by `ShotCapture`), `--quit` (after the shot, or right after setup without one), `--headless-run=<days>` with `--balance-out=<dir>` and `--balance-stamp=<text>`. A problem prints one `[boot]` error; scripted runs (`--quit`, `--shot`, `--headless-run`) then exit 1, interactive runs keep going. Scenario worlds turn autosave off. `--sim-speed`, `--sim-rate-probe` and `--cam-*` stay with SimDriver and WorldView; `--cam-*` now override single fields of the preset.
- **Camera presets in the view.** `WorldView._apply_debug_args` reads `/root/Boot`'s `camera` (a `ScenarioCamera` or null) and calls `IsoCamera.snap_to(focus, yaw_step, size)`. A preset for another map only warns until M1-09 adds map switching. **For M0-10:** `screenshot.ps1` can pass `--scenario --camera --time --shot --quit`; the 200-tick warm-up, fixed size and `-Sequence` are yours. M0-10 also wires `PixelViewport` into `main.tscn` (not done here).
- **Adding metrics** (doc on `MetricSource`): a `class_name X extends MetricSource` anywhere under `src/` with `source_id()`, `columns()` and `sample(world) -> Array` (one int/float per column, read-only, deterministic); `order()` sets column position (core = 0, default 100). It's found automatically; column names must be unique. CONTENT §12 checks aren't implemented: the markdown has a placeholder section for them.
- **For M0-11:** `bench.ps1` can reuse `ScenarioLoader`/`ScenarioRun` and the `Boot` pattern (add a `--bench=<s>` branch). `scenario save <name>` (TECH §10 console) can write `Scenario.to_dict()`; a recorder needs commands with timing, which the format doesn't have yet (all apply on tick 0). Add an optional `"at_minute"` per entry if needed.
- **Decisions** (small gaps, decided here).
  - `time` in a scenario is its **start** time (before commands); `--time` on the command line jumps the clock **after** setup. Both skip the clock without simulating.
  - Scenario commands that are rejected are errors (the scenario is stale), but the world is still built; `ScenarioRun.is_ok()` is false.
  - The balance CSV has one row per game hour **after** the scenario setup (no row 0; the start values are in the markdown table). Columns: `run_hour`, then the metric sources.
  - The headless balance run happens synchronously in `Boot._ready`; the main scene is still instanced once before the quit (cheap: about 1 s total).
- **Gotchas.**
  - `godot.ps1`/`common.ps1` set `$outDir` in the caller's scope, and PowerShell names are case-insensitive, so a script parameter called `$OutDir` gets overwritten when you dot-source them. `balance.ps1` copies it to `$balanceOut` first.
  - `--check-only -s` can't resolve autoload names, and any script depending on `palette.gd` fails to compile under the all-warnings override until `palette.gd`'s `unsafe_*` warnings are fixed.
  - Godot imports nothing for `scenarios/*.json`; an export build must include them in the export filter (M6), like `data/*.json`.

---

### M0-09 · Art pipeline proof and style frame — **GATE G1**
Status: done (G1 approved 2026-12-06, superseded by M0-09b) · Branch: task/M0-09-art-pipeline · Workstream: ART + VIEW · Depends on: M0-06 (M0-10 for the screenshot)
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
- [x] **The user approves the frame or gives notes.** Iterate until approved. **Don't start M1 art before then.** Approved 2026-12-06 (via M0-09b, px3).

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

### M0-09b · Pixel-art style pass — part of **GATE G1**
Status: done (G1 approved by the user 2026-12-06 at px3) · Branch: task/M0-09b-pixel-look · Workstream: ART + VIEW · Depends on: M0-09
Read: ART §1–7, §4a, §13 (revised at G1), GDD §7, §9.3, §9.4

Build (orchestrator brief, 2026-12-06, after the G1 note "closer to a pixel look"):
- A reusable pixel pipeline (ART §4a): low internal resolution, nearest-neighbour upscale, the pixel scale as a parameter, UI at full resolution, texel snapping with a sub-pixel offset, 1 px outlines, no MSAA/FXAA, no tilt-shift.
- World-space pixel texture detail per palette swatch, and Bayer-dithered band and shadow edges.
- The fixes from the first G1 review: the lantern pool read as a green disc, the rice cooker read as a second head, the chef was hidden behind the case, the lawn was empty, the coast was blocky, the salmon bunched.
- Two frames (ART §13 revised): Frame A, the farm exterior (coast, tank with salmon, pipe, rice tiles, the shack as a closed facade, an export dock with a carrier drone carrying a crate). Frame B, the kitchen interior map (import hatch, a short belt with crates, rice cooker, nigiri station, the pass with plates, a server carrying a plate to 2 customers, near walls cut low).
- Renders at pixel scales 2, 3 and 4 of Frame A, and Frame B at the recommended scale, plus night shots.

Acceptance:
- [x] `tools/style_lab.ps1 -Scene farm|kitchen -PixelScale 1..8` renders both frames. The finals are in the main checkout's `out/screens/g1_pixel/`.
- [x] `tools/test.ps1` passes (235 tests, including 5 new PixelSnap tests). No new warnings: checked with every GDScript warning raised to an error. The only remaining hits are on lines that were already on main.
- [x] Every new model is built by `tools/build_assets.ps1` and stays within budget.
- [x] **The user picks a pixel scale and approves the frames, or gives notes (G1).** Approved 2026-12-06: px3.

Notes for next agent:
- **Run it.** `tools/style_lab.ps1 [-Scene farm|kitchen] [-Camera <preset>] [-PixelScale 3] [-Hour 17.5] [-Zoom n] [-Name x] [-ShotDir dir] [-NoOutline] [-Interactive]`.
  - Farm presets: overview, default, tank, paddy, shop, coast, rotated. Kitchen presets: overview, line, dining.
  - Interactive keys: 1–9 switch presets, `[` and `]` change the hour, O toggles outlines, P cycles the pixel scale.
  - The parameter is `-ShotDir`, not `-OutDir`. Dot-sourcing `godot.ps1` defines `$outDir`, and PowerShell variables are case-insensitive, so a parameter named `-OutDir` gets silently overwritten.
- **Finals** (in `out/screens/g1_pixel/` of the main checkout): `g1b_farm_px2/px3/px4`, `g1b_farm_night_px3`, `g1b_farm_tank_px3`, `g1b_kitchen_overview/line/dining/night_px3`. The iteration history is in the worktree's `out/screens/g1b_v0…v6_*`.
- **Recommended scale: px3.** At 1080p that's 640 × 360 internal, with beans about 40–57 px tall. px2 is too clean and reads as a low-res render; px4 makes beans and the drone mushy and coarsens the detail patterns.
- **Pipeline** (`src/view/pixel/`):
  - `PixelViewport` (SubViewportContainer) owns a SubViewport. It sizes itself to `(ceil(window / scale) + 2 × margin) × scale`, keeps the stretch filter at nearest, and turns off MSAA, SSAA, TAA and debanding on the SubViewport.
  - Each frame, at `process_priority` 10000 (after every camera script), it snaps the current Camera3D to a world-anchored texel grid in view space. It then shifts itself by the remainder, rounded to whole screen pixels, so panning stays smooth while static pixels stay put.
  - The snap maths is in `PixelSnap` (static and unit-tested).
  - Public API: `pixel_scale`, `snap_camera`, `margin_px`, `adopt(node)`, `internal_size()`, `screen_to_internal()`, `internal_to_screen()`, and the signal `internal_size_changed`.
- **Plugging into the game (not done here, to keep shared files untouched; small task for M0-06 follow-up or M1):**
  - In `main.tscn`, put `WorldView` (with its Camera3D, rig and `ScreenPostFx`) under `PixelViewport/SubViewport`, and keep the UI CanvasLayer outside it, so it renders at full resolution.
  - `IsoCamera` works unchanged: the SubViewportContainer forwards input with positions converted to internal pixels, and the snap runs after it. When the camera itself picks a position under the mouse, use `screen_to_internal()`. Use `internal_to_screen()` to place UI over world objects.
  - Zoom should use discrete steps (ART §4a), or ortho sizes that keep the texel size a tidy number.
  - Then call `PixelDetail.enable(true)` once, set `ScreenPostFx.pixel_mode = true`, and leave MSAA off on the SubViewport.
  - Pixel scale 1 is the old smooth look, at full resolution with MSAA; `StyleLabScene.set_pixel_scale()` shows the toggle.
- **Pixel detail** (`assets/shaders/pixel_detail.gdshaderinc`, `PixelDetail`):
  - `pd_pixel()` gives world-anchored view-plane pixel coordinates.
  - A 64 × 16 `detail_map` (built from `PixelDetail.RULES`) maps each palette cell and tone column to a pattern kind (R) and an alt swatch (G): grass, sand, path, soil, stone, wood, roof, leaves, crop, fabric.
  - `pd_apply()` swaps the UV to another tone or to the alt swatch per pixel, so everything stays on palette.
  - Foliage forces the leaves pattern (`PD_FOLIAGE`).
  - To add a pattern, add a kind and a rule. Nothing changes in the models.
  - Toon shading dithers band edges (`band_dither`) and the sun-shadow edge with a 4 × 4 Bayer matrix on the same pixel grid (the `v_pix` varying), so the dither never swims.
  - Omni lights use plain N·L (not half-Lambert), or a lantern lights the roof above it.
- **Outlines:** `ScreenPostFx.pixel_mode` sets `outline_post.pixel_lines`. That gives 1 px silhouettes in plum, and creases one-sided (right and down neighbours only) in a darker shade of the surface under them. Each instance has its own material.
- **Water:** all three water shaders have a `pixel_detail` branch: hard dithered depth bands, 1 px crest and foam lines, and single-pixel sparkles that re-roll 3 × per second.
- **Lighting:**
  - `TimeOfDayRig.tilt_shift` now defaults to false. `TimeOfDayRig.sample_keys(h)` is static, and `glow_level()` was added.
  - New `InteriorLightRig` for room maps:
    - a plum void background
    - a key light over the cut-low near walls, tinted by the hour
    - warm ambient light
    - `add_lamp(pos, energy, range)`
    - `min_glow` 1.3, so lanterns stay lit indoors
- **Frames:**
  - `StyleLabScene` is the shared base: it parses the arguments, applies presets, and handles the pixel-scale toggle and the keys.
  - `style_frame.tscn` plus `StyleFrameLayout`, `StyleFrameRestaurant` (a closed facade with a lantern whose light energy follows the rig's glow), `StyleFrameYard` (export dock, belt, carrier drone, flowers, fences, signpost) and `StyleLabShore` (corner chamfers and fillets on the coast).
  - `style_kitchen.tscn` plus `StyleKitchenLayout`.
  - `BeanAnimator` gained `CARRY_PLATE`.
  - `FishSchool` cruise gives each fish its own orbit radius, so the school spreads around the tank.
  - `Palette.cell_of(swatch)` was added.
- **New models and triangle counts** (budget):
  - `belt_straight` 348, `item_crate_rice` 476, `item_crate_salmon` 580, `logistics_export_dock` 836, `drone_carrier` 528 (rotors are the separate parts `rotor_0..3`), `kitchen_import_hatch` 340.
  - `dish_salmon_nigiri` 220, `station_nigiri` 716, `machine_stand` 104, `restaurant_pass` 418, `restaurant_table` 292.
  - `decor_plant_pot` 342, `decor_noren_curtain` 200, `decor_menu_board` 224, `decor_flowers` 262, `decor_fence` 176, `decor_signpost` 210, `decor_barrel` 220.
  - `building_room_small` 1,844: 10 × 7, back walls at full height and near walls as 0.55 m stubs.
  - `building_shack` 3,010: lit shoji panes on three walls.
  - Scripts: `asset_src/blender/logistics/logistics.py`, `kitchen/kitchen.py`, `nature/decor_outdoor.py`, `restaurant/room.py`.
- **Meshy:** not used. 0 generations, 0 credits.
- **Self-review against ART §4a** (on the px3 finals):
  - *Strengths:*
    - The image reads as hand-made pixel art, not a downscaled render. Grass has blades, specks and dithered patches; roofs have tile courses; wood has grain; the sand is speckled.
    - Shadows are dithered and plum-tinted, with clean 1 px outlines and no shimmer while panning (unit-tested snap).
    - The coast is now a soft, chamfered line with dithered surf bands.
    - The salmon spread around the tank.
    - The facade has warm windows and a lantern that gives a dithered pool at night.
    - The drone and its crate read over the dock.
    - The kitchen reads instantly as a line from hatch to belt to cooker to station to pass, feeding a cozy dining room. It's well lit at golden hour and at night.
  - *Weaknesses:*
    - The rice paddy plants look scratchy at this scale.
    - The left beach is a wide flat sand area.
    - The drone is small at overview zoom.
    - The cook works with their back to the camera, partly in front of the station.
    - The server's plate is small.
    - At night the lantern pool turns the grass bright green-yellow rather than warm.
    - The vignette (inside the pixel layer) darkens the corners a little; consider turning it down for pixel mode.
- **Suggested doc changes** (not made):
  - ART §2: drop the tilt-shift mention; §4a supersedes it.
  - ART §11: add the new models above.
  - ART §3: confirm the proposed swatches (`skin_*`, `steel_dark`).
  - ART §4a: record the chosen scale once the user picks.

---

### M0-10 · Screenshot harness
Status: done · Branch: task/M0-10-screenshot-harness · Workstream: VIEW · Depends on: M0-06, M0-08

Build:
- `tools/screenshot.ps1 -Scenario -Camera -Time [-Size 1920x1080]`. It launches windowed, warms up 200 ticks, waits for shaders to compile (a fixed number of frames), saves the PNG and quits.
- Camera presets per scenario (position, yaw step, zoom).
- A `-Sequence` option that saves 5 frames 0.5 s apart, for checking animation.
- Orchestrator note (G1): wire the approved pixel pipeline into the game. In `main.tscn`, put `WorldView` (camera, light rig, `ScreenPostFx`) under `PixelViewport/SubViewport` at `pixel_scale = 3`, keep the UI CanvasLayer outside it at full resolution, call `PixelDetail.enable(true)` and set `ScreenPostFx.pixel_mode = true`. Make camera zoom use discrete steps. Screenshots from the harness must come out pixel-rendered. See the M0-09b card notes.

Acceptance:
- [x] Running it twice in a row produces PNGs at the same size, with the same framing. Two runs of `tools/screenshot.ps1 -Scenario style_frame -ShotDir out/screens/run1|run2` gave 1920 x 1080 PNGs that are **pixel-identical** (0 of 2,073,600 pixels differ, checked with a System.Drawing LockBits compare).
- [x] It works when another window has focus (it doesn't need focus). Every capture pins `FocusManager` to ACTIVE (log: `UNFOCUSED -> ACTIVE (forced)` right after `ACTIVE -> UNFOCUSED (startup)`), so an unfocused window renders at full rate; `test_shot_capture.gd` covers the pin. All captures in this task were taken with the Windows session locked, so the lock screen (`LockApp`) held the foreground the whole time. A real "other app in front" run could not be made: my focus-holder window was refused the foreground (held 0 of 55 polls), and Godot reports itself focused behind the lock screen (the same quirk M0-07 found), so the `window focused:` note in the `[shot]` line read "yes". Worth one manual run with the screen unlocked: start `tools/screenshot.ps1`, click another window. **Confirmed 2026-12-07 by the orchestrator:** a `style_frame` capture taken while a focus holder started after the game window held the foreground logged `window focused: no` and rendered completely at 1920 × 1080.

Evidence (2026-12-06):
- `tools/test.ps1`: 41 scripts, 346 tests, 3,072 asserts, all pass. New: `tests/view/test_main_scene.gd` (pixel wiring at scale 3, UI outside, scale 1 turns the look off, rig follows the clock, picking lands on the drawn tile at 16 points near tile corners with a snapped camera), `tests/view/test_shot_capture.gd`; zoom-step tests added to `test_iso_camera.gd` and `test_view_input.gd`; `--warmup-ticks` to `test_boot_args.gd`.
- Warnings: every script loads clean under a temporary root `override.cfg` raising every GDScript warning to an error (`return_value_discarded` left at 0), run through `test_scripts_parse.gd`. The pre-existing hits (`palette.gd`, `time_of_day_rig.gd`, `fish_school.gd`, `style_frame.gd`, `style_lab_terrain.gd`, `test_project_settings.gd`) were silenced with a temporary `@warning_ignore_start` so their dependents compiled, then reverted; the override was deleted.
- Screenshots (opened and checked; `out/screens/` of the worktree): `style_frame_default.png`, `_overview.png`, `_tank_f0..f4.png` (sequence), `_rotated.png`, `_default_2130.png` (night), `empty_default.png`. Checked against `docs/art/g1/`: the image is a clean 3 x 3 screen-pixel grid (640 x 360 internal at 1080p, plus margins), 1 px plum outlines, Bayer-dithered grass patches with blade specks, speckled sand, a gravel path, dithered sun shadows, deep-teal sea with single-pixel sparkles and crest lines, the night palette matches `g1b_farm_night_px3`. The structures are the M0-08 placeholder boxes (expected). Not like the reference yet: the coast is tile-stepped with small lit bank "teeth" at convex corners, the shallows read as flat wet sand without the reference's light surf bands, the lawn is a flat plane (no turf lip).

Notes for next agent:
- **Screenshots.** `tools/screenshot.ps1 -Scenario <name> [-Camera <preset>] [-Time HH:MM] [-Size 1920x1080] [-Sequence] [-WarmupTicks 200] [-DelayFrames 120] [-ShotDir out/screens] [--pixel-scale=1 ...]` writes `out/screens/<scenario>_<camera>[_<HHMM>].png` (`_f0`..`_f4` with `-Sequence`, 0.5 s apart). It deletes old output first and fails (exit 1) if a file is missing.
  - What it runs: `godot --fixed-fps 60 --resolution WxH --position 40,40 -- --scenario= --camera= --time= --warmup-ticks=200 --shot= --shot-delay-frames=120 --shot-size=WxH [--shot-sequence=5 --shot-interval=0.5] --quit`.
  - **`--fixed-fps 60` is what makes runs identical**: every frame is exactly 1/60 s, so the sim ticks, shader `TIME` and the camera snap repeat exactly. Without it you get the same framing but water sparkles and the like differ.
  - Warm-up: `Boot` simulates `--warmup-ticks` after the scenario, *then* applies `--time` (which moves the clock forward, so a 17:30 scenario warmed up to 17:54 ends at day 2, 17:30). Without `-Time` the script passes the scenario's own `time`, so shots always show the scenario hour.
  - `-Camera` defaults to the scenario's `default_camera` (name used in the file name; `start` when there is none).
  - In any `--shot` run the tile cursor is hidden (`--cursor=none` is the default there), so the mouse position never shows up in a shot. `--cursor=center` still works.
  - `ShotCapture` also takes `--shot-size` (fails if the image comes out another size: the window must fit the screen), `--shot-sequence`, `--shot-interval`; its `[shot]` line logs whether the window had focus.
- **Pixel wiring (main.tscn).** `Main` (Node, `main.gd`) > `PixelViewport` (scale 3) > `SubViewport` > `WorldView`; `UI` (CanvasLayer) is a sibling of `PixelViewport`, so UI is full resolution. `main.gd` calls `set_pixel_scale(UserArgs --pixel-scale or 3)`, which sets the scale and `WorldView.set_pixel_mode(scale > 1)` (= `ScreenPostFx.pixel_mode` + `PixelDetail.enable`). Put HUD and menus under `UI`; use `PixelViewport.internal_to_screen()` to place UI over world objects.
- **WorldView now carries the G1 look**: a `TimeOfDayRig` (its hour follows the sim clock once per game minute, so `--time` picks the lighting) and `ScreenPostFx` replace the placeholder sun, environment and ocean. The sun's shadow range is fitted to the zoom (`IsoCamera.DISTANCE + 1.2 x size`, 2 splits). The sea is one `water_sea` plane at `PlaceholderTiles.WATER_Y` plus an open-sea floor; `SEA_SIZE` 4096.
- **Terrain**: `ToonTiles` (new) builds palette-UV toon blocks for `TerrainView`, so `PixelDetail` patterns apply: grass_mid lawn, sand_light beach, `sand_light:2` path (ROAD), stone rocks. Water kinds are drawn as their seabed (SHALLOW 0.26 m deep = shallow band, SEA 1.25 m = deep band) and land blocks get a bank-and-slope skirt so the sea shader draws a foam line at the shore. Land top heights are unchanged (`PlaceholderTiles.TOP_HEIGHT`, still used by the cursor and the structure boxes). `PlaceholderTiles.build_mesh/build_material` are now unused; delete them when the real terrain lands. The tile-stepped coast is the M0-05 grid; smoothing it (corner chamfers like `StyleLabShore`) is terrain-art work for M1.
- **Zoom** is discrete: `IsoCamera.ZOOM_STEPS` = 8, 10, 13, 17, 22, 28, 36, 46, 60 (`zoom_step_at(pos, steps)`, `next_zoom_step()`). The wheel steps one level per notch (fractional touchpad notches add up). `snap_to()` and `zoom_at()` still take any size, so scenario presets like 40 work; the wheel then moves to the neighbouring level.
- **Picking through the pixel layer.** The image on screen is the *unsnapped* camera's view drawn at the container's base position (the snap and the sub-pixel image offset cancel). So `TileCursor` picks with the camera as IsoCamera left it (before `PixelViewport` snaps it, `process_priority` 10000) and the mouse converted by `PixelViewport.screen_to_pick()` / `pointer_position()`, which leave the image offset out. Code that picks *after* the snap must use `screen_to_internal()` (offset included) instead. `test_main_scene.gd` checks this at 16 points 0.2 m inside tile corners, with a camera off the texel grid.
- **Decisions** (small gaps, decided here): `--warmup-ticks` lives in `Boot`/`BootArgs` (any world, not just scenarios); the shot pins FocusManager rather than adding a new arg; `main.tscn`'s root became a plain `Node` (it was a `Node3D` with nothing 3D left at the top); `--pixel-scale` is a debug arg until the settings menu exists.
- **Gotchas.** A Godot window reports itself focused behind the Windows lock screen, so the `window focused:` note can't prove anything while the session is locked. `--check-only` can't resolve autoloads, so lint by loading every script (`test_scripts_parse.gd`) with the override in place.

---

### M0-11 · Debug console and overlay
Status: done · Branch: task/M0-11-debug-tools · Workstream: CORE · Depends on: M0-02, M0-08
Read: TECH §10

Build:
- The backtick console with the commands in TECH §10. It's extensible: systems register their own commands.
- The F3 overlay: fps, tick ms (average and p99), ticks behind, entity counts, focus state.
- `tools/bench.ps1` skeleton: runs a scenario for N seconds and writes `out/bench/<scenario>.md`.
- **`tools/lint.ps1`** (added by the orchestrator 2026-12-06). Headless runs don't print GDScript warnings, so "no new warnings" can't be checked yet. Write a temporary, git-ignored `override.cfg` that raises every GDScript warning to an error, run `--headless --check-only -s <file>` (or one load pass) over every `.gd` file in `src/` and `tests/`, report the result, and remove the override. Fix the existing `unsafe_call_argument` in `tests/integration/test_project_settings.gd`. Add the lint step to the CLAUDE.md task checklist. The lint must end clean on main: also fix the existing warnings that M0-05, M0-08 and M0-09b reported in `palette.gd` (its `unsafe_*` warnings block linting every file that depends on it), `fish_school.gd`, `style_lab_terrain.gd`, the `style_frame*.gd` files, `time_of_day_rig.gd` and `counter_add_command.gd`.

Acceptance:
- [x] `ff 1d` on the empty scenario advances one game day. `speed 16` works in debug builds.
- [x] `tools/bench.ps1 -Scenario empty` writes a report.

Evidence (2026-12-06, after merging main with M0-10):
- `tools/test.ps1`: 45 scripts, 382 tests, 3,354 asserts, all pass. M0-11 adds 4 scripts and 36 tests: `tests/sim/test_debug_commands.gd` (13), `tests/integration/test_console.gd` (15), `test_tick_stats.gd` (3), `test_bench.gd` (5).
- `tools/lint.ps1`: `checked 196, failed 0`, `PASS: no GDScript warnings`. A planted file with an unused variable and a Variant method call fails with `src/debug/lint_probe/probe.gd:5: The local variable "unused" is declared but never used ...` and `:6: The method "size()" is not present on the inferred type "Variant" ...`, exit 1; `override.cfg` is gone afterwards in both cases.
- `ff 1d` / `speed 16`: `test_ff_one_day_on_the_empty_scenario_advances_one_game_day` (coarse and `live`: day + 1, same time, +12,000 ticks) and `test_driver_context_drives_the_sim_driver` (through the real `SimDriver` autoload: `SimDriver.speed == 16`, ff applies a queued `coins` command, the jump's wall time isn't owed afterwards). In a real window: `tools/run.ps1 -Scenario empty -Shot out/screens/m0-11_console.png -ShotDelayFrames 120 --debug-console --debug-overlay "--console-exec=help;coins 1234;time 17:30;ff 1d;speed 16;spawn customer tourist"` logged `ff 1d: 12000 ticks (48 coarse steps) in 0.5 ms; now day 2 17:30`, and the overlay reads `speed 16x`, `day 2 17:41 tick 12096` 120 frames later.
- Screenshot (opened and checked): `out/screens/m0-11_console.png`. The console covers the top 42% (dark strip, monospace, typed lines in cyan, the stub reply in red), the overlay sits top-right over it, both at full resolution above the pixel-rendered farm (M0-10 pipeline). Debug UI, so no ART check beyond legibility.
- Bench: `tools/bench.ps1 -Scenario empty` wrote `out/bench/empty.md`: 1920 x 1080, RTX 3080, 1,801 frames in 10 s, fps 180.0 (1% low 180.0, vsync), 100 ticks, tick 0.0152 ms average, 0.0180 ms p99, 0 dropped, 10 entities. `-Headless -Speed 4 -Scenario style_frame -Seconds 3` also works (120 ticks, 40 per s).

Notes for next agent:
- **What exists.**
  - `src/debug/console/`: `ConsoleCommand` (abstract), `ConsoleRegistry` (discovery, `execute(line, ctx)`, `complete(prefix)`), `ConsoleArgs` (tokenize with quotes, `parse_duration` `1d`/`6h`/`90m`/`1d6h30m`/bare minutes, `format_duration`, `parse_time`), `ConsoleReply`, `ConsoleContext` (works on a plain world: tests, headless), `DriverConsoleContext` (forwards to `SimDriver`), `DebugConsole` (the panel), `commands/` (help, coins, time, speed, ff; stubs unlock, spawn, scenario on `StubConsoleCommand`).
  - `src/debug/debug_overlay.gd` (`DebugOverlay`, pure `compose()`), `src/debug/debug_tools.gd` (the `DebugTools` autoload, registered after `Boot`; owns a CanvasLayer at layer 110, so it is not in `main.tscn` and stays at full resolution).
  - Debug sim commands: `DebugSetCoinsCommand` (`debug_set_coins`, `src/sim/economy/`), `DebugSetTimeCommand` (`debug_set_time`, `src/core/`). `SimAdvance` (`src/core/sim_advance.gd`): advance N game minutes now, coarse (fast-forward path) or live. `SimDriver.fast_forward(minutes, coarse)` and `SimDriver.tick_stats` (`TickStats`, `src/app/tick_stats.gd`, last 600 tick durations).
  - Bench: `src/debug/bench/` `BenchProbe` (node) and `BenchReport` (pure markdown writer); `BootArgs` `--bench=<s>`, `--bench-warmup=<s>`, `--bench-out=<file>`; `tools/bench.ps1`.
  - Lint: `tools/lint.ps1` plus `src/debug/lint/lint_runner.gd` (a `SceneTree` main loop: `--lint-list-warnings=<file>` writes the override from the engine's own warning list, `--lint-load` loads every script).
- **Adding a console command** (doc on `ConsoleCommand`): a `class_name X extends ConsoleCommand` anywhere under `src/` with `command_name()` (lower case, unique), `summary()`, `run(ctx, args) -> ConsoleReply`, optionally `usage()` and `details()`. No list to edit. Read through `ctx.get_world()`; change the sim only by `ctx.push_command(some SimCommand)`. A task that builds a stubbed system (M1-10 `spawn`, M3-05 `unlock`) deletes the stub file and adds the real command under the same name.
- **Keys and args.** Actions `debug_console` (physical backtick, the key below Esc) and `debug_overlay` (F3) in `project.godot`. Game args: `--debug-console`, `--debug-overlay`, `--console-exec=<line>;<line>` (runs after `Boot` built the scenario; replies print as `[console] ...`). The console exists only when `OS.is_debug_build()`. In the console: Enter runs, Up/Down history, Tab completes a command name.
- **Lint results (fixed, typing only, no behaviour change).** `palette.gd` (unsafe cast + 5 `float(Variant)`: typed locals and `DataRead.as_float`), `time_of_day_rig.gd` (15: `DataRead.as_float`/`as_string`), `fish_school.gd` (8: the style numbers read once into typed locals before the loop), `style_lab_terrain.gd` (4: typed corner heights), `test_project_settings.gd` (9: typed setting readers). `style_frame*.gd`, `style_lab_scene.gd` and `pixel_detail.gd` only failed because they depend on `palette.gd`; `counter_add_command.gd` was already clean.
- **Decisions** (small gaps, decided here).
  - **`ff` uses the fast-forward path** (`SimWorld.fast_forward_step(30)` per 30 game minutes, remainder tick by tick); `ff <dur> live` steps every tick. Today both give the same result because no system has a real `fast_forward` model yet (only the clock); M4 changes that.
  - **`coins` and `time` are SimCommands** (`debug_set_coins`, `debug_set_time`), so command logs replay them (tested). They apply on the next tick ("applies when the game resumes" while paused). `time` skips forward without simulating, like `--time`; skipped hours push no `hour_started`.
  - **`speed` is not sim state**, so it calls `SimDriver.set_speed` directly (up to 64). The 8 ticks/frame cap (TECH 3.6) still applies: 16x needs 2.7 ticks per frame at 60 fps and fits, but 64x needs 10.7, so at 60 fps it tops out near 48x with `sim_behind` (fine at 144+ Hz). I tried scaling the cap above 4x and reverted it, because M0-02's `test_sim_behind_caps_ticks_per_frame` pins the cap at 64x.
  - **Bench forces the ACTIVE focus state** for the run, so another window in front doesn't cap it at 20 fps; the report says so. Default window 1920 x 1080 (TECH 11). The report compares with the TECH 11 budgets "for reference": they apply to `late_game`, which doesn't exist yet.
  - **Lint loads scripts instead of `--check-only`**, because `--check-only` can't resolve autoload names. The override is generated from the running engine's settings, so a new engine version's new warnings are included automatically.
  - **Keyboard panning pauses while a text field has focus** (`IsoCamera._text_field_focused()`), otherwise WASD typed into the console moved the camera.
- **Gotchas.**
  - A warning in one script makes its dependents fail with "Failed to compile depended scripts"; the lint lists the real line first. Shadowing `name` (a `Node` property) in a GutTest `for` loop is a warning.
  - `tools/lint.ps1` refuses to run (exit 2) when an `override.cfg` already exists at the repo root, rather than overwrite one it didn't write.
  - `scenario save` needs a ScenarioRecorder and per-command timing in the scenario format (M0-08 notes); no task owns it yet.
