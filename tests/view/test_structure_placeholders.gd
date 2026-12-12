extends GutTest
## M0-08: the placeholder structure view draws one box per structure of the
## farm and follows world changes. M1-02: tanks have their real view
## (TanksView), so they get no box. M1-17: the export dock has DockView.


func test_one_box_per_structure_without_a_real_view() -> void:
	var view: StructurePlaceholders = StructurePlaceholders.new()
	add_child(view)
	var run: ScenarioRun = ScenarioRun.start(ScenarioLoader.load_named("style_frame"))
	view.show_world(run.world)
	var farm: WorldGrid = run.world.map(&"farm")
	var tanks: int = farm.structures_of(&"round_tank").size()
	assert_gt(tanks, 0, "the scenario has tanks")
	var docks: int = farm.structures_of(DockSystem.DOCK_DEF).size()
	var machines: int = farm.structures_of(&"fillet_station").size() + farm.structures_of(&"rice_mill").size()
	assert_eq(view.box_count(), farm.structure_count() - tanks - docks - machines,
			"every structure but the tanks, the dock and the machines")
	var tank: PlacedStructure = farm.structures_of(&"round_tank")[0]
	assert_null(view.get_node_or_null("round_tank_%d" % tank.id), "tanks are drawn by TanksView")
	var pump: PlacedStructure = farm.structures_of(&"well_pump")[0]
	var box: MeshInstance3D = view.get_node("well_pump_%d" % pump.id) as MeshInstance3D
	assert_not_null(box)
	if box != null:
		assert_almost_eq(box.position.x, pump.origin.x + 0.5, 0.001, "centred on the 1 x 1 footprint")
		assert_almost_eq(box.position.z, pump.origin.y + 0.5, 0.001)
	view.show_world(SimWorld.new(1))
	assert_eq(view.box_count(), 0, "a world without a farm draws nothing")
	view.free()
