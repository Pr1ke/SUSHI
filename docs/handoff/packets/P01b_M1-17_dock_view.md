# P01b · M1-17 · Dock and hatch on screen
Branch: `task/M1-17-dock-view`. The orchestrator creates it from main, which already has the M1-17 sim. Size: M.
The orchestrator runs you in a separate worktree. Work only there.

## Goal
The M1-17 card's last acceptance item is a screenshot pair: crates sliding into the dock chute on the farm, and crates arriving at the hatch in the shack. Today the farm draws the export dock as a flat placeholder box, and the shack draws no hatch at all. Make both visible with their real models, and make the crate traffic visible.

## Decisions (binding)
- **Farm side.**
  - **New file `src/view/logistics/dock_view.gd`,** `class_name DockView extends Node3D`.
  - It shows each `export_dock` structure of its map with the `logistics_export_dock` model. The model faces -Z, so yaw it 180° at rotation 0 and add `rotation × -90°` (follow how `TankView` or `InteriorFurniture` turn their models). It sits at the footprint centre.
  - **Stock on the deck:** up to 6 crate models, one per full crate in the dock's `inbox` (`units / crate_units`, rounded up). Use `HeldItemModels.model_of(item, HeldItemModels.Carry.CRATE)` for each crate's model. Stack them 3 wide and 2 high on the deck.
  - **On each `crate_sent` event** for a dock on this map: spawn one crate model at the deck's front and tween it into the chute (towards the model's back, down 0.4 m) over 0.8 s, then free it. Use no more than 8 in flight; drop extras.
  - `StructurePlaceholders` skips `export_dock` the way it skips tanks (`TankView.has_model`). Add a `DockView.draws(def_id) -> bool` and use it there.
  - **Mounting:** `TanksView` is the `Tanks` node under `FarmMap` in `src/view/world_view.tscn` (ext_resource `10_tanks`). Add a `Docks` node the same way, with its script set to `dock_view.gd`, following `SimDriver`.
  - It listens and does not poll. It rebuilds when the world is replaced or a structure is placed or removed, and re-reads stock on `crate_sent`, `crate_arrived`, `return_sent`, `return_arrived` and `items_put`/`items_taken` on its map. Look at `TanksView` for the pattern.
- **Shack side.**
  - Add `&"import_hatch": [["kitchen_import_hatch", 0.0, 0.0, 0.0, 180.0]]` to `InteriorFurniture.LOOKS`. The hatch sits in the back wall, facing south into the kitchen. Adjust x/z/yaw by looking at `import_hatch(m)` in `asset_src/blender/logistics/logistics.py` (around line 140) so it sits flush in the wall.
  - **New file `src/view/logistics/hatch_view.gd`,** `class_name HatchView extends Node3D`, for interior maps:
    - up to 4 crates on the hatch's output tiles (2–3, 1), one per full crate of `stock`
    - on `crate_arrived`, a crate slides out of the hatch onto the output tile over 0.6 s
    - mount it wherever `InteriorFurniture` is created for an interior map
- **Scenario:** a new `scenarios/dock.json`, copying the shape of `scenarios/livestock.json`.
  - seed 1717, time "10:00"
  - commands: two `debug_spawn_items` at farm (85, 151), which is the dock origin, so the items go into its inbox: rice 200 and salmon 60, both grade 1, freshness 100
  - `advance_minutes` 3, so crates are mid-transfer
  - camera presets:
    - `default`: map farm, focus [86.5, 152.0], yaw_step 0, size 10
    - `hatch`: map shack, focus [3.0, 2.0], yaw_step 0, size 8
    - `wide`: map farm, focus [84.0, 152.0], size 20
  - `_note`: "M1-17: the export dock loading crates into the shack's import hatch; for the screenshot pair."

## Verified facts
- **The dock** is 3 × 2 at farm (85, 151), rotation 0, linked to `shack`. **The hatch** is 2 × 1 at shack (2, 0), in the north wall, with its output tiles at (2–3, 1).
- **`DockSystem.of(world)`:**
  - `docks() -> Array[DockState]`: `id`, `map_id`, `origin`, `inbox: ItemBuffer`, `return_bay`
  - `hatch_on(map_id) -> HatchState`: `id`, `map_id`, `origin`, `stock: ItemBuffer`, `returns`
  - constants `EVENT_CRATE_SENT` and `EVENT_CRATE_ARRIVED`
- **Events:**
  - `crate_sent`: entity = the dock id; data `{"map", "x", "y", "to_map", "item", "qty"}`
  - `crate_arrived`: entity = the hatch id; data `{"map", "x", "y", "from_map", "item", "qty"}`
- **Other APIs:**
  - `ItemBuffer.units(item := &"")`, `.stacks`
  - `world.content.balance().crate_units` (10)
  - `ModelLibrary.exists(name)`, `ModelLibrary.instantiate(name) -> Node3D`
  - `SimDriver.ticks_advanced(ticks, events)`, `SimDriver.world`
- **Tile space:** tile (x, y) is world x..x+1 and z = y..y+1, so the footprint centre is `origin + size / 2`. Ground height comes from the farm terrain: see how `StructurePlaceholders` or `TanksView` place things on the ground.

## Tests (`tests/view/test_dock_view.gd`)
1. `test_the_dock_gets_its_model_and_no_placeholder`: a new-game world. `DockView` has one model child for the dock, and `StructurePlaceholders` has no box for it.
2. `test_inbox_crates_show_on_the_deck`: put 35 rice in the dock inbox and refresh. 4 crate models show (ceil(35 / 10)), with a cap of 6 for 200 units.
3. `test_crate_sent_spawns_a_flying_crate_that_goes_away`:
   - feed a fake `crate_sent` event through the same handler `ticks_advanced` uses
   - one crate is in flight, and after 1.0 s of `_process`, none is
4. `test_the_hatch_shows_in_the_shack_and_stacks_its_stock`:
   - the `InteriorFurniture` of the shack has the `kitchen_import_hatch` model
   - `HatchView` shows 2 crates for 20 units of stock

## Check and commit
- **Commits:**
  - `M1-17: DockView (dock model, deck crates, crates into the chute)`
  - `M1-17: HatchView and the hatch model in the shack`
  - `M1-17: dock scenario for the screenshot pair`
- Run your tests, the whole `tests/view` folder, and the full suite. Everything must pass, now that the models are on this machine.
- `run_lint` must pass.
- **Don't take screenshots.** The orchestrator takes them, checks them and gives feedback.
- Write the report.
