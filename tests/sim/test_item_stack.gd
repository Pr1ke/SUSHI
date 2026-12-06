extends GutTest
## ItemStack: the shared minimal item unit (orchestrator, before M1-05).


func test_of_clamps_inputs() -> void:
	var s: ItemStack = ItemStack.of(&"salmon", -3, 9, 140.0)
	assert_eq(s.qty, 0)
	assert_eq(s.grade, BalanceDef.GRADES.size() - 1)
	assert_eq(s.freshness, 100.0)
	assert_true(s.is_empty())


func test_dict_round_trip() -> void:
	var s: ItemStack = ItemStack.of(&"paddy_rice", 12, 2, 80.5)
	var back: ItemStack = ItemStack.from_dict(s.to_dict())
	assert_eq(back.item, &"paddy_rice")
	assert_eq(back.qty, 12)
	assert_eq(back.grade, 2)
	assert_eq(back.freshness, 80.5)


func test_merge_rules() -> void:
	var a: ItemStack = ItemStack.of(&"salmon", 1, 1, 90.0)
	assert_true(a.can_merge(ItemStack.of(&"salmon", 4, 1, 90.0)))
	assert_false(a.can_merge(ItemStack.of(&"salmon", 4, 2, 90.0)), "grade differs")
	assert_false(a.can_merge(ItemStack.of(&"salmon", 4, 1, 85.0)), "freshness differs")
	assert_true(a.can_merge(ItemStack.of(&"salmon", 4, 1, 85.0), 5.0))
	assert_false(a.can_merge(null))
	var copy: ItemStack = a.duplicate_stack()
	copy.qty = 7
	assert_eq(a.qty, 1, "copy is independent")
