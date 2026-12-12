# P02d-2 · M1-06 · Carried crates are never lost (review fix)
Branch: `task/M1-06-jobs-staff` (continue it) · Follows P02d · Size: S

## The bug (verified by the orchestrator)
GDD §14 and design §6 say nothing is ever lost. One path in P02d's code loses items:
1. A porter is on leg 1 of a haul, carrying a crate.
2. The drop goals turn out unreachable, so `_request` calls `_unreachable`, which releases the job and sets the member IDLE. It does **not** drop `m.carry`.
3. The member takes its next haul. `JobWork._haul` leg 0 does `m.carry = taken`, which overwrites the crate it still held. Those units are gone.

## Fixes (binding)
1. **`StaffSystem._unreachable`** calls `_drop_carry(world, m)` before it releases the job, and sets `m.leg = 0`.
2. **Every other place that sets `m.job_id = 0`** in `staff_system.gd`, except the normal end in `_finish`, drops the carry first. Grep for `job_id = 0` and check each one. The normal end of leg 1 has already emptied the carry, and a failed leg 1 has dropped the leftovers.
3. **`JobWork._haul` leg 0** appends instead of overwriting: `m.carry.append_array(taken)`. Leg 1 already puts every carried stack.
4. **`StaffSystem.remove_member`**, or whatever removes a member, if it exists: drop the carry first. If no removal exists yet, write that down in the report and change nothing.

## Test (`tests/sim/test_job_producers.gd`)
`test_a_haul_whose_drop_becomes_unreachable_drops_the_crate`:
- **Setup:** the small crop world, a shelf at (4, 4), 10 rice loose at (12, 12), a porter at (8, 8), and `auto_jobs` on.
- **Run** tick by tick until the porter's `leg == 1`, at most 600 ticks.
- **Wall in the shelf:** fill every walkable tile next to it with structures, for example `storage_shelf` or `field_plot` pieces placed through `PlaceStructureCommand` (check which defs block walking with `PathGrid`). Its `to` cell must not be walkable either, so no goal is left.
- **Run 200 more ticks**, asserting on every tick that `Inventory.total_units(world, &"rice")` plus every member's carried rice equals 10.
- **At the end:** the porter carries nothing, and the rice sits in loose piles.
- If walling in turns out awkward with the real defs, move the porter onto a map cell enclosed by shelves instead. The goal is a leg-1 member with no reachable goal. Describe your setup in the report.

## Check and commit
- **Commit** `M1-06: a haul that can't reach its drop puts the crate down (nothing lost)`.
- `test_job_producers` and `test_staff_core` must pass, then the full suite, then `run_lint`.
- Write the report.
