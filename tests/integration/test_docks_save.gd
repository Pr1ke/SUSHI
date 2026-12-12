extends GutTest
## M1-17: the dock and hatch states survive a save round trip — mid-transfer,
## with every crate accounted for — and two runs of the same seed with the same
## commands give the same state hash.

var world: SimWorld


func before_each() -> void:
	world = NewGame.create_world(5)
	world.step()   # the first tick syncs the docks and hatches


func _dock() -> DockState:
	return DockSystem.of(world).docks()[0]


func _hatch() -> HatchState:
	return DockSystem.of(world).hatch_on(NewGame.SHACK)


## The whole save → JSON → load round trip (the pattern of test_storage_save).
func _reload(w: SimWorld) -> SimWorld:
	var doc: SaveDocument = SaveDocument.from_json(SaveDocument.from_world(w).to_json())
	assert_true(doc.is_ok(), doc.error)
	return doc.to_world()


func test_save_load_mid_transfer_keeps_every_crate() -> void:
	var d: DockState = _dock()
	var h: HatchState = _hatch()
	d.inbox.add(ItemStack.of(&"rice", 250, 2, 80.5))
	d.inbox.add(ItemStack.of(&"cucumber", 40, 1, 95.0))
	h.returns.add(ItemStack.of(&"rice_vinegar", 30, 1, 77.25))
	for i: int in 60:   # mid-transfer: some crates are on the way, returns too
		world.step()
	assert_gt(DockSystem.of(world).sent_total(), 0, "crates really moved before the save")
	var loaded: SimWorld = _reload(world)
	assert_eq(loaded.state_hash(), world.state_hash(), "equal right after loading")
	var ld: DockState = DockSystem.of(loaded).docks()[0]
	var lh: HatchState = DockSystem.of(loaded).hatch_on(NewGame.SHACK)
	assert_eq(ld.acc, d.acc, "the transfer accumulator is bit-exact (ExactFloat)")
	assert_eq(ld.return_acc, d.return_acc, "so is the return accumulator")
	assert_eq(ld.sent, d.sent, "the counters survive")
	assert_eq(ld.returned, d.returned)
	assert_eq(ld.inbox.units(&"rice") + lh.stock.units(&"rice"), 250, "every rice unit is in the inbox or the stock")
	assert_eq(ld.inbox.units(&"cucumber") + lh.stock.units(&"cucumber"), 40, "the cucumbers are all somewhere")
	assert_gt(ld.inbox.stacks.size() + lh.stock.stacks.size(), 0, "stacks survived")
	# Every item of the pre-save inbox must exist after the load, with its grade.
	var expected_items: Dictionary[StringName, int] = {}
	for s: ItemStack in d.inbox.stacks:
		expected_items[String(s.item)] = s.qty
	for s: ItemStack in d.inbox.stacks:
		var key: String = String(s.item)
		assert_true(expected_items.has(key), "the item survives")
		var after: int = 0
		for t: ItemStack in ld.inbox.stacks:
			if t.item == s.item and t.grade == s.grade:
				after += t.qty
		for t: ItemStack in lh.stock.stacks:
			if t.item == s.item and t.grade == s.grade:
				after += t.qty
		assert_gte(after, s.qty, "%s grade %d is all in the inbox or the stock" % [key, s.grade])
		expected_items.erase(key)
	assert_eq(expected_items, {}, "every inbox item was checked")
	# Both worlds keep running identically after the load.
	for i: int in 500:
		world.step()
		loaded.step()
	assert_eq(loaded.state_hash(), world.state_hash(), "both worlds stay equal 500 ticks later")


func test_determinism_two_runs() -> void:
	var a: SimWorld = NewGame.create_world(9)
	var b: SimWorld = NewGame.create_world(9)
	assert_eq(a.state_hash(), b.state_hash(), "two fresh worlds agree")
	for w: SimWorld in [a, b]:
		w.step()
		var dw: DockState = DockSystem.of(w).docks()[0]
		dw.inbox.add(ItemStack.of(&"salmon_portion", 800, 2, 70.5))
		DockSystem.of(w).hatch_on(NewGame.SHACK).returns.add(ItemStack.of(&"egg", 25, 1, 88.0))
		for i: int in 2000:
			w.step()
	assert_eq(a.state_hash(), b.state_hash(), "2000 ticks of transfer are deterministic")
	var reloaded: SimWorld = _reload(a)
	for i: int in 500:
		a.step()
		reloaded.step()
	assert_eq(reloaded.state_hash(), a.state_hash(), "a mid-run reload continues identically")
