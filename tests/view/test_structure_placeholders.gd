extends GutTest
## M0-08: the placeholder structure view draws one box per structure of the
## farm and follows world changes.


func test_one_box_per_structure() -> void:
	var view: StructurePlaceholders = StructurePlaceholders.new()
	add_child(view)
	var run: ScenarioRun = ScenarioRun.start(ScenarioLoader.load_named("style_frame"))
	view.show_world(run.world)
	var farm: WorldGrid = run.world.map(&"farm")
	assert_eq(view.box_count(), farm.structure_count())
	var tank: PlacedStructure = farm.structures_of(&"round_tank")[0]
	var box: MeshInstance3D = view.get_node("round_tank_%d" % tank.id) as MeshInstance3D
	assert_not_null(box)
	if box != null:
		assert_almost_eq(box.position.x, tank.origin.x + 1.5, 0.001, "centred on the 3 x 3 footprint")
		assert_almost_eq(box.position.z, tank.origin.y + 1.5, 0.001)
	view.show_world(SimWorld.new(1))
	assert_eq(view.box_count(), 0, "a world without a farm draws nothing")
	view.free()
