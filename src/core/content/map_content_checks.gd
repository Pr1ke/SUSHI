class_name MapContentChecks
extends RefCounted
## Cross-table checks for placeables and maps, run by [ContentValidator]:
## - machine and building ids don't collide ([method ContentDB.placeable] needs
##   one namespace);
## - every starting structure or area of [code]map.json[/code] names a
##   placeable of the right shape (paintable for areas, not for structures) and
##   lies inside its map;
## - a starting [code]interior_map[/code] link is only on a kind of [constant LINKING_KINDS];
## - starting floor and wall styles lie inside their map, and each surface kind
##   has exactly one default style.
## Terrain, ownership and overlap of the starting layout are checked when
## [NewGame] builds it (see [code]tests/sim/test_new_game.gd[/code]).


## The building kinds a starting structure may give an [member MapPlacement.interior_map]
## link to: a restaurant exterior (M1-09) and an export dock (M1-17).
const LINKING_KINDS: Array[StringName] = [&"restaurant", &"export_dock"]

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
		for i: int in map.start_surface_rects.size():
			var rect: Rect2i = map.start_surface_rects[i]
			if rect.size.x <= 0 or rect.size.y <= 0 or not Rect2i(Vector2i.ZERO, map.size).encloses(rect):
				errors.append(ContentError.new("map.json", String(map.id), "start_surfaces[%d].rect" % i,
						"%s doesn't fit inside the %dx%d map" % [rect, map.size.x, map.size.y]))
	_check_surface_defaults(db, errors)
	return errors


## Every surface kind that has styles has exactly one default style.
static func _check_surface_defaults(db: ContentDB, errors: Array[ContentError]) -> void:
	for kind: StringName in SurfaceDef.KINDS:
		var count: int = 0
		var defaults: int = 0
		for s: SurfaceDef in db.all_surfaces():
			if s.kind == kind:
				count += 1
				defaults += 1 if s.is_default else 0
		if count > 0 and defaults != 1:
			errors.append(ContentError.new("surfaces.json", "", "default",
					"exactly one %s style must be the default, found %d" % [kind, defaults]))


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
		if building == null or not (building.kind in LINKING_KINDS):
			errors.append(ContentError.new("map.json", String(map.id), field + ".interior_map",
					"only a restaurant building or an export dock can link an interior map"))
			return
		var target: MapDef = db.map_def(p.interior_map)
		if target == null or target.kind != WorldGrid.KIND_INTERIOR:
			errors.append(ContentError.new("map.json", String(map.id), field + ".interior_map",
					"\"%s\" is not an interior map of map.json" % p.interior_map))
