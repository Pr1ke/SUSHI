# P03c · M1-08 · Machine models, MachineView, status icons and output pops
Branch: `task/M1-08-machines` (continue it) · Follows P03b · Size: M
Design: `docs/handoff/design/M1-08_machines.md` §5. Read ART_AUDIO §3 (palette), §5 (triangle budgets) and §9 (status icon shapes) for the look.

## Goal
The fillet station and the rice mill appear on the farm with their own models, show that they are working, show a status icon when they are stopped, and pop their output when a batch finishes. The card's screenshot item comes after your run; the orchestrator takes the shots.

Commit after each step.

## Step 1: two models. Commit message `M1-08: fillet station and rice mill models`
- **New script `asset_src/blender/farm_machines/farm_machines.py`,** in the style of `asset_src/blender/logistics/logistics.py`: the same imports, `lowpoly_kit as K`, one function per model, and `K.main({...})` at the end with the `"machine"` budget. Read `logistics.py` and the kit (`asset_src/blender/lowpoly_kit.py`: `part`, `box`, `cylinder`, `blob`, the paint names in `palette_def.py`) first.
  - **`machine_fillet_station`,** 2 × 1 tiles, so 2.0 m along X and 1.0 m along Z, centred on the origin, front −Z:
    - a steel table at about 0.8 m with a pale cutting board
    - a salmon lying on the board: a simple blob in the salmon paint, or reuse the idea of `item_crate_salmon`'s fillets
    - a knife rack at the back edge
    - an ice tray on one end, and a small chute or tray for portions on the other
    - one part named `board` (the view bobs it while working)
  - **`machine_rice_mill`,** 2 × 2 tiles (2.0 × 2.0 m), centred:
    - a wooden frame with a funnel hopper on top at about 1.6 m
    - a round stone or steel mill housing below it
    - a spout at the front (−Z) over a sack
    - a crank wheel on one side, as a part named `wheel` (the view spins it while working)
  - Both stay in the machine budget, 400–2000 triangles each.
- **Build them** with the `build_model` tool: `build_model("asset_src/blender/farm_machines/farm_machines.py", "")`. Read its output, fix errors, and keep both inside budget.
- **`assets/LICENSES.md`:** add a row like the M1-09 interior-pieces row: `machine_fillet_station`, `machine_rice_mill`, made by us with `asset_src/blender/farm_machines/farm_machines.py`, 2026-12-12 (M1-08), ours, 0 Meshy credits.
- Commit the script, both `.glb` files and their `.import` files (the commit tool adds `.import` files next to the models).

## Step 2: status icons. Commit message `M1-08: status icon shapes (circle, triangle, octagon)`
- **Three hand-made SVGs** in `assets/icons/ui/`, 64 × 64, flat, with a 4 px outline in `outline` #2B2238. Use the UI colours from `asset_src/blender/palette_def.py`:
  - `status_working.svg`: a circle in `ui_good` #5BAE6A, with a small white check mark in `rice_white` #FFF8EC
  - `status_warning.svg`: a rounded triangle in `ui_warn` #F2A541 with a "!" in `ui_ink` #3B2F2F
  - `status_stopped.svg`: an octagon in `ui_bad` #D9534F with a white bar in `rice_white`
  - ART §9 asks for shape AND colour, for colour-blind safety.
- **`assets/LICENSES.md`:** one row for the three icons, made by us.
- Godot imports SVGs as textures. Commit their `.import` files too.

## Step 3: MachineView. Commit message `M1-08: MachineView (models, working motion, status icons, output pops)`
**New file `src/view/machines/machine_view.gd`,** `class_name MachineView extends Node3D`. Copy the structure of `src/view/logistics/dock_view.gd` (read it first): `_ready` binds to `SimDriver.world_changed` and `ticks_advanced`, plus `show_world`, `rebuild`, `handle_events` and `_place`.
- **`const MODELS := {&"fillet_station": "machine_fillet_station", &"rice_mill": "machine_rice_mill"}`,** and `static func draws(def_id) -> bool`, true for the keys whose model `ModelLibrary.exists(...)`. Kitchen stations stay drawn by `InteriorFurniture`; M1-11 adds their icons.
- **Placement:** footprint centre, ground height like `DockView._ground`, yaw `180 - 90 * rotation` if the model faces −Z like the dock's (check your model's front).
- **Working motion** in `_process`, cheap and only for machines whose status is WORKING (read the status from `MachineSystem.machine(id).status` when `machine_status` arrives, and keep a local dict):
  - the `board` part bobs ±0.02 m at 2 Hz
  - the `wheel` part spins 180°/s
  - find the parts with `find_child(name, true, false)`; when a part is missing, do nothing
- **Status icon:** a `Sprite3D` 1.6 m above the machine, billboard, `pixel_size` chosen so it reads about 0.5 m wide, `no_depth_test` false, unshaded. Textures:
  - WORKING: no icon (a working machine needs no badge)
  - NO_INPUT and NO_STAFF: `status_warning.svg`
  - OUTPUT_FULL and BROKEN: `status_stopped.svg`
  - IDLE: no icon
  - Load the textures once, with `load()` in `_ready`.
- **Output pop** on `machine_batch_done` for a machine of this map: spawn the first output item's crate model (`HeldItemModels.model_of(item, HeldItemModels.Carry.CRATE)`, scaled like DockView's crates), rise 0.8 m over 0.7 s, then free it. At most 6 at once.
- **Mounting:** a `Machines` node under `FarmMap` in `src/view/world_view.tscn`, with a new ext_resource, exactly like the `Docks` node that M1-17 added.
- **`StructurePlaceholders`** skips `MachineView.draws(def_id)`, like the dock (see the existing `or DockView.draws(...)`).
- **Tests** in `tests/view/test_machine_view.gd`, following `tests/view/test_dock_view.gd`:
  1. a placed fillet station gets its model, and StructurePlaceholders draws no box for it
  2. a fake `machine_status` event with `output_full` shows the stopped icon, `working` hides it, and `no_input` shows the warning icon (expose `icon_texture_of(id) -> Texture2D`, null when hidden)
  3. a fake `machine_batch_done` spawns one pop, which is gone after 0.8 s of `update_pops(delta)`
  4. after a structure removal event, the model is gone

## Check and commit
- Run `tests/view`, then the full suite, then `run_lint`. Everything must pass. `test_structure_placeholders` may need the machines subtracted, like the dock.
- Don't take screenshots. The orchestrator shoots `scenarios/machines.json` (from P03b) after your run.
- Write `docs/handoff/reports/P03c.md`, with the triangle counts of both models.
