extends GutTest
## TankState save form keeps the output buffer's tile (orchestrator fix after M1-05).


func test_output_cell_survives_save() -> void:
	var t: TankState = TankState.new()
	t.id = 7
	t.map_id = &"farm"
	t.def_id = &"round_tank"
	t.water = TankWater.new()
	t.output = ItemBuffer.create(ItemBuffer.OUTPUT, &"farm", Vector2i(42, 116), 7)
	t.output.add(ItemStack.of(&"salmon", 3))
	var back: TankState = TankState.from_dict(t.to_dict())
	assert_eq(back.output.cell, Vector2i(42, 116), "a tank removed right after a load drops its harvest where it stood")
	assert_eq(back.output.units(&"salmon"), 3)


func test_older_saves_without_cell_still_load() -> void:
	var t: TankState = TankState.new()
	t.water = TankWater.new()
	t.output = ItemBuffer.create(ItemBuffer.OUTPUT, &"farm", Vector2i(5, 5), 0)
	var data: Dictionary = t.to_dict()
	data.erase("cell")
	assert_eq(TankState.from_dict(data).output.cell, Vector2i.ZERO)
