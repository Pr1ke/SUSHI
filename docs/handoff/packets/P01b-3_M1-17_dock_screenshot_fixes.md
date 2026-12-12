# P01b-3 · M1-17 · Fixes found in the dock screenshots
Branch: `task/M1-17-dock-view` (the worktree you are in). Size: S.
The orchestrator took the screenshots of `scenarios/dock.json`. Three problems showed up, and their causes are verified below. Fix exactly these, add the tests, and change nothing else.

## 1. Items spawned at the dock before the first tick land loose, not in the inbox (sim)
- **Cause.** `DockSystem` registers its docks lazily, in `_sync(world)` on its first tick. Scenario commands run before any tick, so `DebugSpawnItemsCommand.apply` puts the stock through `Inventory.put_at`, finds no dock buffers, and drops all 260 units as a loose pile at (85, 151). The dock inbox stays empty and nothing ships. The orchestrator confirmed this headless: inbox 0 at ticks 26 and 226, and a loose pile of 260 at the dock origin.
- **The same problem was solved for storages:**
  - `StorageSystem.storage_at(world, map_id, cell)` registers a storage placed earlier this tick, because commands run before the system
  - `DebugSpawnItemsCommand.apply` calls it first
- **Fix:**
  - **In `src/sim/logistics/dock_system.gd`** add the following, with `##` docs. It must not change any state beyond what the next tick's `_sync` and `_apply_structure_events` would do anyway.
    ```gdscript
    ## The dock covering [param cell] of [param map_id], or null. Registers the
    ## docks and hatches of a world no tick has run in yet, and a dock placed
    ## earlier this tick (commands run before this system), like
    ## [method StorageSystem.storage_at].
    func dock_at(world: SimWorld, map_id: StringName, cell: Vector2i) -> DockState:
    ```
    - call `_sync(world)`
    - look up the BUILDING-layer occupant at `cell`
    - if it is an `export_dock` structure, call `_ensure_dock(world, map_id, s)` and return `_docks[s.id]`
    - otherwise return null
  - **In `src/sim/items/debug_spawn_items_command.gd`,** `apply`: right after the `storage_at` line, add
    ```gdscript
    var docks: DockSystem = DockSystem.of(world)
    if docks != null:
        docks.dock_at(world, map_id, cell)
    ```
    Update the class doc's first sentence so it also says the export dock's inbox is filled.
- **Test** in `tests/sim/test_docks.gd`, `test_items_spawned_at_the_dock_before_the_first_tick_go_into_its_inbox`:
  - `NewGame.create_world(...)` the way the other tests in that file build their world, with **no** `step()` before the command
  - apply `DebugSpawnItemsCommand.new(&"farm", Vector2i(85, 151), &"rice", 200)` through the same path the other tests use for commands
  - the dock's inbox holds 200 rice, and there is no loose pile at (85, 151) (`StorageSystem.of(world).loose_at(&"farm", Vector2i(85, 151)) == null`, or it holds 0 units)
  - after one `world.step()` the dock still holds the same buffer (same units or fewer, but none were lost)
- **Also check** that the full suite's state hashes still match (`test_scenarios.gd` and the save tests). Report any test that changed.

## 2. The hatch model is buried behind the shack's back wall (view)
- **Cause.** `InteriorLayout.floor_rect` is `Rect2i(1, 1, 14, 10)`, so the back wall stands on the floor edge at z = 1.0 (`InteriorRoom.THICK` 0.16, just outside the floor). The hatch structure covers (2, 0)–(3, 0), and `InteriorFurniture.piece` puts its root at the footprint centre, z = 0.5. With today's LOOKS entry `["kitchen_import_hatch", 0.0, -0.27, 0.0, 180.0]`, the model sits at z ≈ 0.23. Its frame (0.35 deep) and outlet lip (to 0.58 in front) end before z ≈ 0.81, so all of it is behind the wall face and nothing shows.
- **Fix:** the LOOKS entry becomes `[["kitchen_import_hatch", 0.0, 0.42, 0.0, 180.0]]`. The model origin is then at z ≈ 0.92, the frame sits in the 0.16 m wall, and the lip sticks out into the kitchen.
- If a test asserts the old offset, update it to the new value only.

## 3. The hatch slide starts inside the wall (view)
- `HatchView.SLIDE_FROM` is `Vector3(0.5, 0.26, 0.05)`, measured from the hatch origin (2, 0), so z = 0.05 is behind the wall too.
- Make it `Vector3(1.0, 0.3, 1.1)`: the opening's centre (the footprint is 2 wide), at lip height, just in front of the wall.
- `SLIDE_TO` stays.

## 4. Scenario timing
- The 20-crate hatch fills about 5 game minutes after the start. After that nothing moves, so a shot taken later shows no crates in flight.
- In `scenarios/dock.json`, set `"advance_minutes": 2`, and append this to `_note`: ` Shoot with --warmup-ticks=0: the hatch is full about 5 game minutes in, and the traffic stops then.`

## Check and commit
- **Commits:**
  - `M1-17: spawned items reach a dock no tick has registered yet`, for fix 1 and its test
  - `M1-17: hatch set into the back wall; slide from the opening; shot timing`, for 2–4
- Run `tests/sim/test_docks.gd`, `tests/view`, then the full suite and `run_lint`. Everything must pass.
- Don't take screenshots.
- Write the report.
