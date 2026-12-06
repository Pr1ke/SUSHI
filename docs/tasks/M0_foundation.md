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
Status: review · Branch: task/M0-02-sim-core · Workstream: CORE · Depends on: M0-01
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
Status: review · Branch: task/M0-03-content-db · Workstream: CORE · Depends on: M0-02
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
Status: review · Branch: task/M0-06-iso-camera · Workstream: VIEW · Depends on: M0-01 (uses stubs until M0-05 is done)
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
- **Orchestrator change (2026-12-05):** the sim can't place tanks, crops or restaurants until M1. So build the style frame as a **hand-assembled showcase scene**, `src/debug/style_lab/style_frame.tscn`, not as a sim scenario. Its camera must match ART §2. Capture `out/screens/style_frame_overview.png` from it. Rebuilding it as a real `style_frame` scenario moves to M1-16.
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
- **`tools/lint.ps1`** (added by the orchestrator 2026-12-06). Headless runs don't print GDScript warnings, so "no new warnings" can't be checked yet. Write a temporary, git-ignored `override.cfg` that raises every GDScript warning to an error, run `--headless --check-only -s <file>` (or one load pass) over every `.gd` file in `src/` and `tests/`, report the result, and remove the override. Fix the existing `unsafe_call_argument` in `tests/integration/test_project_settings.gd`. Add the lint step to the CLAUDE.md task checklist.

Acceptance:
- [ ] `ff 1d` on the empty scenario advances one game day. `speed 16` works in debug builds.
- [ ] `tools/bench.ps1 -Scenario empty` writes a report.

Notes for next agent: —
