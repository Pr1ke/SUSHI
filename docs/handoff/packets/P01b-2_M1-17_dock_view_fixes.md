# P01b-2 · M1-17 · Dock and hatch view fixes (after review)
Branch: `task/M1-17-dock-view` (the worktree you are in). Size: S.
P01b is committed. The orchestrator's review found the bugs below. Fix them, add the tests, and change nothing else.

## Fixes (binding)
1. **`DockView._read_dock` leaks deck crates when the stock shrinks.**
   - Today the old nodes past the new count stay as children of the model, so they stay on screen after the dock sent them.
   - Free every old node at index `>= crates`.
   - Test `test_deck_crates_go_away_when_the_inbox_empties`: 35 rice gives 4 crates. Take all the rice out of the inbox and refresh: 0 crates, and the dock model has no crate children left.
2. **`DockView` flight path.** The packet says the crate ends in the chute "towards the model's back, down 0.4 m". Today `FLY_TO.y == FLY_FROM.y`. Make `FLY_TO.y = FLY_FROM.y - 0.4`. Keep x and z.
3. **`DockView.map_id` doc comment** says "empty means the map SimDriver is on", which the code does not do. Change it back to `## The map drawn.`
4. **`HatchView`: the sliding crates are never shown.**
   - `_slide_out` makes a node and appends it to `_slide_nodes`, but nothing calls `add_child` on it, so it never enters the tree.
   - `rebuild()` also calls `_clear_sliding()`, so the next stock event (one comes almost every tick) frees every crate still sliding.
   - Fix both:
     - `rebuild()` clears only the stock crates
     - the slides are cleared only in `show_world` (a new world) and on a structure change on this map
     - `_slide_out` calls `add_child(node)` (it already runs after the rebuild in `handle_events`)
   - Test `test_a_crate_arrival_slides_a_crate_that_stays_through_stock_events`:
     - feed a fake `crate_arrived` for the shack's hatch, then a batch with only an `items_put` on `shack`
     - `sliding_count()` is still 1, and the sliding node `is_inside_tree()` (the test adds the view to the tree with `add_child_autofree`)
     - after 0.7 s of `update_sliding`, `sliding_count()` is 0
5. **`HatchView` placement.**
   - `STOCK_SLOTS`, `SLIDE_FROM` and `SLIDE_TO` are metres from the hatch's origin, but nothing puts the view there.
   - In `rebuild()`, set `position = Vector3(hatch.origin.x, 0.0, hatch.origin.y)` when a hatch exists. Interior floors are at y 0, as in `InteriorFurniture`; check that file and use its floor height if it has one.
   - Test: after `build`, `position` equals `Vector3(2, 0, 0)` for the shack hatch at (2, 0).

## Check and commit
- **Commit** `M1-17: dock and hatch view fixes (deck leak, slides kept, hatch placement)`.
- `tests/view` must pass, then the full suite, then `run_lint`.
- Don't take screenshots.
- Write the report.
