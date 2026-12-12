# P01-4 · M1-17 · Review fixes to three test updates
Branch: `task/M1-17-dock-hatch` (continue it) · Follows P01-3 · Size: S

The orchestrator reviewed P01-3 and found three problems in the test updates. Fix exactly these, run the named test files, and commit once at the end. Read only the files named here.

## 1. `tests/sim/test_interior_map.gd`: restore a dropped assertion
`test_the_import_hatch_site_is_reserved_in_the_back_wall` lost the check that the hatch's **output tiles** (row y 1, under the hatch) stay free. The zone note reserves them for the hatch's output and a belt. Inside the existing `for x: int in range(site.position.x, site.end.x):` loop, after the `terrain_at` assertion, add back:
```gdscript
		assert_eq(shack.occupant(WorldGrid.Layer.BUILDING, x, 1), EntityStore.NONE, "its output tile is free")
```
Keep the rest of your hatch assertions.

## 2. `tests/integration/test_economy_save.gd`: put the original scenario back and fill the hatch first
In `test_pending_orders_and_the_ledger_round_trip`, replace everything from the start of the function body through the line `assert_eq(SupplierSystem.of(w).orders().size(), 1, "a van is on the road")` with the original flow below, plus one hatch fill. That restores the scenario exactly: a full shelf, and sugar that has nowhere to go.
```gdscript
	var w: SimWorld = _world()
	# M1-17: hatch items (rice, sugar) land in the shack's import hatch first. Fill
	# its stock so they fall back to the farm shelf, as this scenario expects.
	var hatch: HatchState = DockSystem.of(w).hatch_on(NewGame.SHACK)
	var crate_units: int = w.content.balance().crate_units
	hatch.stock.add(ItemStack.of(&"rice", hatch.stock.capacity * crate_units))
	GridTestSupport.run(w, PlaceStructureCommand.new(FARM, &"storage_shelf", Vector2i(62, 120)))
	GridTestSupport.run(w, BuyFromSupplierCommand.new(&"rice", 30))
	GridTestSupport.run(w, BuyFromSupplierCommand.new(&"feed_pellet", 30))
	_advance(w, GameClock.TICKS_PER_HOUR * 3)
	GridTestSupport.run(w, BuyFromSupplierCommand.new(&"sugar", 5))
	assert_eq(SupplierSystem.of(w).orders().size(), 1, "a van is still on the road")
```
Then change the later pin back to the original:
```gdscript
	assert_eq(SupplierSystem.of(loaded).pending_units(), 5, "the sugar had no crate free on the full shelf (and the hatch was full), and still waits")
```

## 3. `tests/sim/test_supplier.gd`: fix the `_fill_hatch` doc comment
The orchestrator checked: the filler's grade makes no difference, and all 8 tests pass with a grade-1 filler. The dock never takes from the hatch stock. Replace the helper's doc comment and filler line with:
```gdscript
## Fills the shack's import hatch stock to capacity (M1-17 added the hatch to the
## starting structures), so a hatch delivery finds no room there and falls back
## to the farm storage: the path these tests are about.
func _fill_hatch() -> void:
	var h: HatchState = _hatch()
	assert_not_null(h, "the shack starts with an import hatch")
	var crate_units: int = world.content.balance().crate_units
	h.stock.add(ItemStack.of(&"rice", h.stock.capacity * crate_units))
	assert_eq(h.stock.units(&"rice"), h.stock.capacity * crate_units, "the hatch stock is full")
```

## Check and commit
- Run `run_tests` with the filters `test_interior_map`, `test_economy_save` and `test_supplier`. All must pass.
- If `test_economy_save` fails, report the exact message. Don't change anything else to make it pass.
- Commit with the message `M1-17: review fixes to the interior map, economy save and supplier tests`.
- Write `docs/handoff/reports/P01-4.md` (5 lines are enough).
