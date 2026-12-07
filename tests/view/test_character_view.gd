extends GutTest
## M1-07: CharacterView draws a bean per snapshot on its map, interpolates
## between tick positions with alpha, follows the source's revision, and
## shows carried items, tools and bubbles. The stub source moves like a mover.

var _view: CharacterView = null
var _src: StubCharacterSource = null


func before_each() -> void:
	_src = StubCharacterSource.new()
	_view = CharacterView.new()
	_view.alpha_override = 0.0
	add_child(_view)
	_view.set_source(_src)


func after_each() -> void:
	_view.free()


func test_one_bean_per_character_on_the_shown_map() -> void:
	_src.add_actor(CharacterSnapshot.make(1, &"owner", &"farm", Vector2(1.5, 1.5)), [])
	_src.add_actor(CharacterSnapshot.make(2, &"cook", &"shack", Vector2(2.5, 2.5)), [])
	_view.update_beans(0.016)
	assert_eq(_view.bean_count(), 1, "only the farm's people")
	assert_not_null(_view.bean(1))
	_view.map_id = &"shack"
	_view.update_beans(0.016)
	assert_eq(_view.bean_count(), 1)
	assert_not_null(_view.bean(2), "switching maps shows the shack's people")
	_src.remove_actor(2)
	_view.update_beans(0.016)
	assert_eq(_view.bean_count(), 0, "removed people disappear")


func test_positions_interpolate_between_ticks() -> void:
	var s: CharacterSnapshot = _src.add_actor(CharacterSnapshot.make(1, &"server", &"farm", Vector2(0.5, 0.5)), [
		StubCharacterSource.walk_to(Vector2(10.5, 0.5)),
	] as Array[StubCharacterSource.Step])
	_src.advance_ticks(1)
	var stride: float = StubCharacterSource.WALK_SPEED / StubCharacterSource.TICKS_PER_SECOND
	assert_almost_eq(s.pos_curr.x - s.pos_prev.x, stride, 0.0001, "one tick of walking")
	_view.alpha_override = 0.0
	_view.update_beans(0.016)
	assert_almost_eq(_view.bean(1).position.x, s.pos_prev.x, 0.0001, "alpha 0: previous tick")
	_view.alpha_override = 0.5
	_view.update_beans(0.016)
	assert_almost_eq(_view.bean(1).position.x, s.pos_prev.x + stride * 0.5, 0.0001, "alpha 0.5: halfway")
	assert_almost_eq(_view.bean(1).position.z, 0.5, 0.0001, "tile y is world z")
	assert_eq(_view.bean(1).animator().state, BeanAnimator.State.WALK)


func test_ground_height_and_seats() -> void:
	_view.ground_height = func(_p: Vector2) -> float: return 0.25
	var s: CharacterSnapshot = CharacterSnapshot.make(1, &"customer", &"farm", Vector2(3.5, 3.5))
	_src.add_actor(s, [StubCharacterSource.act(CharacterSnapshot.SIT, 100)] as Array[StubCharacterSource.Step])
	_view.update_beans(0.016)
	assert_almost_eq(_view.bean(1).position.y, 0.25 + CharacterBean.SEAT_HEIGHT, 0.0001, "on the stool")


func test_held_items_tools_and_bubbles() -> void:
	var s: CharacterSnapshot = CharacterSnapshot.make(1, &"owner", &"farm", Vector2(0.5, 0.5))
	_src.add_actor(s, [])
	s.held_item = &"salmon"
	_view.update_beans(0.016)
	var b: CharacterBean = _view.bean(1)
	assert_eq(b.animator().state, BeanAnimator.State.CARRY, "a crate goes over the head")
	assert_not_null(b.held_node())
	assert_almost_eq(b.held_node().position.y, BeanAnimator.CARRY_CRATE_POS.y, 0.001)
	s.held_item = &"salmon_nigiri"
	_view.update_beans(0.016)
	assert_eq(b.animator().state, BeanAnimator.State.CARRY_PLATE, "a dish is carried on a plate")
	s.held_item = &""
	s.activity = CharacterSnapshot.WORK_NET
	_view.update_beans(0.016)
	assert_null(b.held_node(), "put down")
	assert_eq(b.animator().state, BeanAnimator.State.WORK_NET)
	assert_not_null(b.tool_node(), "net in hand")
	assert_eq(b.tool_node().name, "char_tool_net")
	assert_true(b.fx_node() != null and b.fx_node().visible, "a splash at the net, so the work reads when zoomed out")
	s.bubble = CharacterSnapshot.BUBBLE_DISH
	s.bubble_item = &"kappa_maki"
	_view.update_beans(0.016)
	assert_true(b.bubble_node().visible)
	var cell: Vector2 = b.bubble_node().get_instance_shader_parameter(&"cell")
	assert_eq(cell, Vector2(BubbleIcons.cell_for(CharacterSnapshot.BUBBLE_DISH, &"kappa_maki")))
	s.bubble = &""
	s.activity = CharacterSnapshot.HAPPY
	_view.update_beans(0.016)
	assert_false(b.bubble_node().visible)
	assert_true(b.fx_node().visible, "a heart floats up")


func test_the_bean_turns_to_face_its_way() -> void:
	var s: CharacterSnapshot = _src.add_actor(CharacterSnapshot.make(1, &"customer", &"farm", Vector2(5.5, 5.5)), [
		StubCharacterSource.walk_to(Vector2(5.5, 15.5)),
	] as Array[StubCharacterSource.Step])
	_src.advance_ticks(1)
	for i: int in 60:
		_view.update_beans(1.0 / 60.0)
	var front: Vector3 = -_view.bean(1).global_transform.basis.z
	assert_almost_eq(front.z, 1.0, 0.02, "walking toward +y faces +z")
	assert_eq(s.activity, CharacterSnapshot.WALK)


func test_role_change_rebuilds_the_look() -> void:
	var s: CharacterSnapshot = CharacterSnapshot.make(1, &"customer", &"farm", Vector2(0.5, 0.5))
	_src.add_actor(s, [])
	_view.update_beans(0.016)
	s.role = &"chef"
	_view.update_beans(0.016)
	assert_eq(_view.bean(1).role, &"chef")
	assert_not_null(_view.bean(1).find_child("char_acc_hachimaki", true, false))


func test_stub_loops_are_deterministic() -> void:
	var a: StubCharacterSource = StubCasts.beans()
	var b: StubCharacterSource = StubCasts.beans()
	a.advance_ticks(500)
	b.advance_ticks(500)
	for i: int in a.all().size():
		assert_eq(a.all()[i].pos_curr, b.all()[i].pos_curr)
		assert_eq(a.all()[i].activity, b.all()[i].activity)
	assert_eq(a.all()[0].role, &"owner")


func test_the_owner_walks_carries_and_works() -> void:
	var src: StubCharacterSource = StubCasts.beans()
	var boss: CharacterSnapshot = src.all()[0]
	var seen: Dictionary = {}
	for t: int in 300:
		src.advance_ticks(1)
		var key: String = String(boss.activity)
		if not boss.held_item.is_empty() and boss.is_moving():
			key = "carry"
		seen[key] = true
	for want: String in ["walk", "carry", "work_chop", "work_net", "work_plant", "bow"]:
		assert_true(seen.has(want), "the Owner's loop includes %s" % want)
	# The phase table the screenshots use lands in the right phases.
	var phases: Dictionary = {"walk": "walk", "carry": "walk", "chop": "work_chop", "net": "work_net",
			"plant": "work_plant", "bow": "bow"}
	for phase: String in phases:
		var probe: StubCharacterSource = StubCasts.beans()
		probe.advance_ticks(DataRead.as_int(StubCasts.OWNER_PHASES[phase]))
		var o: CharacterSnapshot = probe.all()[0]
		assert_eq(String(o.activity), str(phases[phase]), "phase %s" % phase)
		if phase == "carry":
			assert_eq(o.held_item, &"salmon", "carrying a crate")


func test_stress_cast_has_300_beans_on_separate_tiles() -> void:
	var src: StubCharacterSource = StubCasts.stress_customers()
	assert_eq(src.all().size(), StubCasts.STRESS_COUNT)
	var tiles: Dictionary = {}
	for s: CharacterSnapshot in src.all():
		tiles[Vector2i(s.pos_curr.floor())] = true
	assert_eq(tiles.size(), StubCasts.STRESS_COUNT, "nobody starts on someone else's tile")
