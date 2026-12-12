extends GutTest
## M1-06: [member BuildingDef.entry] — the optional staff entry tile of a
## restaurant facade. The shack data carries it, other kinds reject it, and the
## farm world tile it gives is walkable.

const FARM_ENTRY: Vector2i = Vector2i(82, 155)


func _content_with(entries: Array[Dictionary]) -> ContentDB:
	return GridTestSupport.content_with_buildings(entries)


func test_the_shack_defines_its_entry_at_4_5() -> void:
	var db: ContentDB = ContentDB.load_all()
	var shack: BuildingDef = db.building(&"shack")
	assert_not_null(shack)
	assert_eq(shack.kind, &"restaurant")
	assert_eq(shack.entry, Vector2i(4, 5), "the shack entry is the tile under its door")


func test_entry_on_another_kind_is_an_error() -> void:
	var entries: Array[Dictionary] = []
	entries.append({"id": "odd_shelf", "name": "Odd shelf", "kind": "storage", "category": "farm",
			"size": [1, 1], "storage": "ambient", "capacity": 4, "cost": 100, "unlock": "start",
			"entry": [0, 1]})
	var db: ContentDB = _content_with(entries)
	var found: bool = false
	for e: ContentError in db.errors:
		if e.field == "entry" and e.message == "only applies to restaurant buildings":
			found = true
	assert_true(found, "an entry on a storage building reports the error\n%s" % "\n".join(db.error_lines()))


func test_the_shack_entry_is_walkable_on_the_farm_at_82_155() -> void:
	var world: SimWorld = NewGame.create_world(8)
	var def: BuildingDef = world.content.building(&"shack")
	assert_eq(def.entry, Vector2i(4, 5))
	var facades: Array[PlacedStructure] = []
	for s: PlacedStructure in world.map(NewGame.FARM).structures():
		if s.def_id == &"shack":
			facades.append(s)
	assert_eq(facades.size(), 1, "one shack facade on the farm")
	var s: PlacedStructure = facades[0]
	var world_entry: Vector2i = s.origin + WorldGrid.rotate_offset(def.entry, def.size, s.rotation)
	assert_eq(world_entry, FARM_ENTRY, "the entry tile under the door")
	var grid: PathGrid = PathGrid.build(world, NewGame.FARM)
	assert_true(grid.is_walkable(world_entry), "the entry tile is walkable")
