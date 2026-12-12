# P05d · M1-11 · Kitchen view: plates on the pass, plates carried, dirty plates, station icons, steam
Branch: `task/M1-11-kitchen`, after P05c. Size: M.
Design: `docs/handoff/design/M1-11_kitchen.md` (packet plan, P05d). Read the reports of P05a–c first (`docs/handoff/reports/P05a.md`, `P05b.md`, `P05c.md`) for the names they used.

## Goal
You can watch the kitchen work:
- plates appear on the pass and leave it
- cooks and servers carry plates
- dirty plates wait at the seats
- the stations show a warning when they can't work
- the rice cooker steams while it cooks

A `kitchen_rush` scenario shows all of it. The orchestrator takes and checks the screenshots.

Commit after each step.

## Verified facts
- **`src/view/maps/interior_furniture.gd`:**
  - `LOOKS` lists the models per def, footprint-local `[model, x, z, y, yaw]`
  - the pass is `restaurant_pass` plus **two static `dish_salmon_nigiri` props** (the G1 frame's dressing) at y 0.89
  - stations: `station_nigiri`, `station_maki`, and `machine_stand` + `machine_rice_cooker`
  - it rebuilds after ticks that placed or removed structures on its map
- **`src/view/characters/held_item_models.gd`:**
  - `PLATE_MODELS` (dish id → model; only `salmon_nigiri` has one), `DEFAULT_PLATE`
  - `carry_of(item, content)` returns `Carry.PLATE` for `&"plate"` and for every dish id
  - `BeanAnimator.State.CARRY_PLATE` holds it at `CARRY_PLATE_POS`
- **`src/view/characters/staff_character_source.gd` ~63:** `snap.held_item = m.carry[0].item if not m.carry.is_empty() else &""`. It doesn't know `StaffMember.plate` (P05a) or `dirty_plates` (P05c) yet.
- **`src/view/machines/machine_view.gd`:**
  - draws the farm machines (`MODELS`)
  - status icons: `WARN_ICON` for NO_INPUT and NO_STAFF, `STOP_ICON` for OUTPUT_FULL and BROKEN, none when WORKING or IDLE
  - seeds the statuses from `MachineSystem` in `rebuild`
  - `ICON_HEIGHTS` per def
  - the kitchen stations are machines too (M1-08), but MachineView skips them because they have no entry in `MODELS`
- **Assets:**
  - `asset_src/blender/kitchen/kitchen.py` builds the kitchen models through `K.main({...})` with a budget class per model (`"dish"`, `"prop"`, `"machine"`); `dish_salmon_nigiri` and `_nigiri(...)` are the pattern
  - build with the `build_model` tool (`script: "kitchen/kitchen.py"`, `only: <name>`); every new model gets a row in `assets/LICENSES.md` (made by us)
- **Kitchen state** (P05a–c): `RestaurantState.pass_plates: Array[Plate]` (`Plate.dish`, `stale`), `dirty_at_seats: Dictionary[int, int]` (seating structure id → plates), `StaffMember.plate`, `StaffMember.dirty_plates`.
- **Scenarios:** `scenarios/lunch_rush.json` and `machines.json` are the pattern.
  - Commands that exist: `debug_spawn_items` (see `scenarios/dock.json` for putting items into a buffer), `hire_staff`, `debug_spawn_customers`, `debug_set_arrivals`, `debug_stub_pass`, `place_structure`.
  - The screenshot tool advances `SHOT_WARMUP` ticks; the orchestrator sets it.

## Step 1: two dish models. Commit message `M1-11: kappa maki and dirty plate models`
- **`dish_kappa_maki`:** a small plate with 6 cucumber roll slices (a nori-dark ring, white rice, a green centre), in the style and budget of `dish_salmon_nigiri`.
- **`dish_plate_dirty`:** the same plate, empty, with a few crumbs and a sauce smear.
- Add both to `K.main` with budget `"dish"`, build them, and add the `LICENSES.md` rows.
- **`HeldItemModels`:** `PLATE_MODELS[&"kappa_maki"] = "dish_kappa_maki"`, and `&"plate"` (dirty or empty) → `"dish_plate_dirty"`.

## Step 2: what the staff carry. Commit message `M1-11: staff carry plates`
- **`StaffCharacterSource`:**
  - `held_item` = the plate's dish when `m.plate != null`
  - else `&"plate"` when `m.dirty_plates > 0`
  - else the first carried crate's item, as before
- **Test** (`tests/view/test_staff_character_source.gd`): a member with a plate shows its dish, one with dirty plates shows `&"plate"`, and one with a crate still shows the crate.

## Step 3: KitchenView. Commit message `M1-11: KitchenView (pass plates, dirty plates, station icons, steam)`
**`src/view/maps/kitchen_view.gd`** (`class_name KitchenView extends Node3D`), built next to InteriorFurniture for restaurant maps. Find where `InteriorFurniture` is created and do the same.

It refreshes on `SimDriver.ticks_advanced`, but only redraws what changed. Keep a signature per part, for example the pass plate dishes joined into a string.

- **Plates on the pass:**
  - up to `pass_slots` slots, evenly along the pass top: the pass is 3 tiles wide, the slots run along its x at y 0.89, and they turn with the structure's rotation like InteriorFurniture's pieces
  - each slot shows the dish model of its plate (`HeldItemModels.model_of(dish, Carry.PLATE)`)
  - a stale plate is drawn a little darker (a modulate, or swap its materials' albedo × 0.7; keep it cheap)
  - **remove the two static plates from `InteriorFurniture.LOOKS[&"pass"]`:** the real plates replace them
- **Dirty plates at the seats:** for each seating structure with `dirty_at_seats > 0`, up to 4 `dish_plate_dirty` models on its top, at the seat positions (counter: in front of the stools; table: on the table top), one per plate in order.
- **Station icons:**
  - over each machine on the map that InteriorFurniture draws (rice_cooker, nigiri_station, maki_station), the same icons as MachineView: WARN for NO_INPUT and NO_STAFF, STOP for OUTPUT_FULL and BROKEN
  - move the icon logic into a small shared helper (`MachineStatusIcons`, static: the texture for a status, the height per def) that MachineView and KitchenView both use, rather than copying it
  - seed the statuses from `MachineSystem`, and update them on `machine_status` events
- **Steam:**
  - while the rice cooker is WORKING, a few soft white puffs rise from its lid: 3 small low-poly spheres or quads with an unshaded, semi-transparent material, looping up 0.6 m over 1.5 s and fading
  - no GPU particles (the pixel look; see ART_AUDIO for the effects style)
- **Tests** (`tests/view/test_kitchen_view.gd`, with a built world; view tests elsewhere show how):
  - 2 plates on the pass give 2 plate nodes
  - after one is served, 1
  - 1 dirty plate at the counter gives 1 dirty plate node
  - a station with status NO_INPUT has the warning icon
  - the steam is visible only while the rice cooker is WORKING

## Step 4: the scenario. Commit message `M1-11: kitchen rush scenario`
**`scenarios/kitchen_rush.json`:** the shack at weekday 12:00, the kitchen running for real (no stub pass):
- the hatch stocked with `debug_spawn_items`: salmon_portion 20, shari 20 (so the rice cooker isn't needed at first), cucumber 10, nori_sheet 10
- the Owner, Aiko (cook) and Sora (server) on the shack (`hire_staff`)
- `debug_spawn_customers` for 3 groups of 2 and 2 of 1
- `advance_minutes` long enough that plates sit on the pass, a server carries one, guests eat, and one group has left dirty plates. Try 20, look at the state in a test, and adjust.
- camera presets `default` (the kitchen and the pass) and `wide` (the whole shack)

**Test** in `tests/integration/test_scenarios.gd`: the scenario runs clean, and after the advance at least 1 plate has been served and `clean_plates` is below the start count. **No prints**, and no probe messages.

## Check and commit
- Full suite, then `run_lint`. Everything must pass. Files stay under 400 lines, with tabs.
- Write `docs/handoff/reports/P05d.md`: what each part draws, and the scenario's state after the advance (plates on the pass, served, dirty).
