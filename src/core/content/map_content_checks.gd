class_name MapContentChecks
extends RefCounted
## Cross-table checks for placeables and maps, run by [ContentValidator]:
## - machine and building ids don't collide ([method ContentDB.placeable] needs
##   one namespace);
## - every starting structure or area of [code]map.json[/code] names a
##   placeable of the right shape (paintable for areas, not for structures) and
##   lies inside its map;
## - a starting [code]interior_map[/code] link is only on a restaurant building.
## Terrain, ownership and overlap of the starting layout are checked when
## [NewGame] builds it (see [code]tests/sim/test_new_game.gd[/code]).


## The errors found in [param db], in a stable order.
static func check(db: ContentDB) -> Array[ContentError]:
	var errors: Array[ContentError] = []
	for building: BuildingDef in db.all_buildings():
		if db.machine(building.id) != null:
			errors.append(ContentError.new("buildings.json", String(building.id), "id",
					"also used by a machine: machine and building ids must be unique together"))
	for map: MapDef in db.all_map_defs():
		for i: int in map.start_structures.size():
			_check_placement(db, map, map.start_structures[i], "start_structures[%d]" % i, errors)
		for i: int in map.start_areas.size():
			_check_placement(db, map, map.start_areas[i], "start_areas[%d]" % i, errors)
	return errors


static func _check_placement(db: ContentDB, map: MapDef, p: MapPlacement, field: String,
		errors: Array[ContentError]) -> void:
	var def: PlaceableDef = db.placeable(p.def_id)
	if def == null:
		errors.append(ContentError.new("map.json", String(map.id), field + ".def",
				"unknown machine or building \"%s\"" % p.def_id))
		return
	if p.is_area() and not def.is_paintable():
		errors.append(ContentError.new("map.json", String(map.id), field + ".def",
				"\"%s\" is not paintable: use start_structures" % p.def_id))
		return
	if not p.is_area() and def.is_paintable():
		errors.append(ContentError.new("map.json", String(map.id), field + ".def",
				"\"%s\" is painted: use start_areas" % p.def_id))
		return
	var size: Vector2i = p.area_size if p.is_area() else WorldGrid.rotated_size(def.size, p.rotation)
	var rect: Rect2i = Rect2i(p.origin, size)
	if not Rect2i(Vector2i.ZERO, map.size).encloses(rect):
		errors.append(ContentError.new("map.json", String(map.id), field,
				"%s at %s doesn't fit inside the %dx%d map" % [p.def_id, rect, map.size.x, map.size.y]))
	if not p.interior_map.is_empty():
		var building: BuildingDef = def as BuildingDef
		if building == null or building.kind != &"restaurant":
			errors.append(ContentError.new("map.json", String(map.id), field + ".interior_map",
					"only a restaurant building can link an interior map"))
