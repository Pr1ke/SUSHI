class_name BuildingDef
extends PlaceableDef
## A placeable that runs no recipe: seating, storage, tanks, water devices,
## pipes, painted plots and restaurant exteriors. File:
## [code]data/buildings.json[/code].
## [codeblock]
## {"id": "round_tank", "name": "Round tank", "kind": "container", "category": "farm",
##  "size": [3, 3], "volume_m3": 2, "draw_lpm": 10, "cost": 4000, "unlock": "start"}
## {"id": "field_plot", "name": "Field", "kind": "plot", "category": "farm",
##  "layer": "ground", "terrain": ["land"], "stacks_with": ["pipe"], "cost": 0, "unlock": "start"}
## [/codeblock]
## Name, category, size, prices, unlock and placement come from [PlaceableDef].

## What it is, so placement knows what entity to create. Extend this list when a
## new kind of building arrives.
## - [code]seating[/code], [code]storage[/code]: restaurant and farm furniture.
## - [code]container[/code]: holds water and livestock (tanks, CONTENT §4).
## - [code]water_source[/code]: pumps water into a network (well pump, sea intake).
## - [code]pipe[/code]: one pipe tile on the pipe layer.
## - [code]plot[/code]: painted as an area on the ground layer (fields, paddies);
##   [member PlaceableDef.cost] is per tile.
## - [code]restaurant[/code]: a closed building exterior on the farm whose
##   interior is its own map (M1-09).
## - [code]pass[/code], [code]wash[/code], [code]waste[/code]: restaurant interior
##   pieces (CONTENT §5): the pass where plates wait, the wash station, the
##   waste bin. Their behaviour comes with M1-11.
## - [code]door[/code]: a doorway in an interior map's wall (customers enter
##   through the front door, M1-10; the Owner crosses maps through it, M1-06).
## - [code]export_dock[/code]: the farm building that ships crates to a linked restaurant
##   map (M1-17, CONTENT §5). Carries [member storage], [member capacity],
##   [member throughput_per_min] and [member return_capacity].
## - [code]import_hatch[/code]: the fixed back wall of a restaurant interior that the
##   export docks feed (M1-17, CONTENT §5). Carries [member storage], [member capacity]
##   and [member return_capacity].
const KINDS: Array[StringName] = [&"seating", &"storage", &"container", &"water_source", &"pipe",
		&"plot", &"restaurant", &"pass", &"wash", &"waste", &"door", &"export_dock", &"import_hatch"]

## The kinds that hold items and so must state their climate and crate capacity (M1-05, M1-17).
const STORAGE_KINDS: Array[StringName] = [&"storage", &"export_dock", &"import_hatch"]
## Storage climates (GDD §8.5); [code]&""[/code] for non-storage buildings.
const STORAGE: Array[StringName] = [&"ambient", &"cold", &"freezer"]
## Water types a source delivers (GDD §8.1).
const WATER: Array[StringName] = [&"fresh", &"salt"]

## One of [constant KINDS].
var kind: StringName = &"seating"
## Customer seats it provides (0 for non-seating).
var seats: int = 0
## Storage climate, one of [constant STORAGE]; required for [code]storage[/code] buildings.
var storage: StringName = &""
## How many crates it holds ([code]storage[/code] only). A crate is
## [member BalanceDef.crate_units] units of one item (CONTENT §6).
var capacity: int = 0
## Crates per game minute the dock ships to its linked import hatch
## ([code]export_dock[/code] only, M1-17, CONTENT §5). Must be > 0.
var throughput_per_min: float = 0.0
## Crates the return chute and the return bay hold ([code]export_dock[/code] and
## [code]import_hatch[/code] only, M1-17). Must be >= 1.
var return_capacity: int = 0
## Water volume in m³ ([code]container[/code] only).
var volume_m3: float = 0.0
## Litres per minute it draws from its network ([code]container[/code] only).
var draw_lpm: float = 0.0
## Litres per minute it supplies ([code]water_source[/code] only).
var supply_lpm: float = 0.0
## Water type it supplies, one of [constant WATER] ([code]water_source[/code] only).
var water: StringName = &""
## Fixed water temperature in °C, or NAN when it follows the season (sea intake).
var water_temp_c: float = NAN
## The crop plot type it paints, one of [constant CropDef.PLOTS] ([code]plot[/code] only):
## which crops grow on it ([member CropDef.plots]) and how it is watered ([CropSystem]).
var plot_type: StringName = &""
## True for pieces fixed to the room (the front door, later the import hatch):
## they can't be removed ([RemoveStructureCommand]).
var fixed: bool = false
## Staff entry tile of a restaurant facade ([code]restaurant[/code] only, M1-06):
## a local offset in the unrotated footprint frame, which may lie outside the
## footprint. Vector2i(-1, -1) (the default) means none; then the first work tile
## of the facade is used ([class MapDoors.entry_tile]).
var entry: Vector2i = Vector2i(-1, -1)
## Kind of guest seat it provides (seating buildings only, M1-10): one of
## [constant SEAT_KINDS]; segments prefer kinds through [class CustomerDef.seats].
var seat_kind: StringName = &""
## Local seat tiles (seating buildings only, M1-10), one per seat, inside the
## footprint. Guests stand on them; the cell and facing rotate with the structure.
var seat_tiles: Array[Vector2i] = []

## Seat kinds a seating building may offer (M1-10).
const SEAT_KINDS: Array[StringName] = [&"counter", &"table", &"belt"]


## True for painted area kinds ([code]plot[/code]).
func is_paintable() -> bool:
	return kind == &"plot"


## Reads an entry of [code]buildings.json[/code].
static func read(r: ContentEntryReader) -> BuildingDef:
	var def: BuildingDef = BuildingDef.new()
	def._read_head(r)
	def.kind = r.req_enum("kind", KINDS)
	def.seats = r.opt_int("seats", 0, 0, 64)
	if def.kind == &"seating" and def.seats <= 0:
		r.error("seats", "must be > 0 for a seating building")
	if def.kind in STORAGE_KINDS:
		def.storage = r.req_enum("storage", STORAGE)
		def.capacity = r.req_int("capacity", 1, 100000)
	else:
		for field: String in ["storage", "capacity"]:
			if r.has(field):
				r.error(field, "only applies to storage buildings")
	def._read_logistics(r)
	def._read_water(r)
	var entry_offset: PackedInt32Array = r.int_list("entry", 2, false)
	if entry_offset.size() == 2:
		def.entry = Vector2i(entry_offset[0], entry_offset[1])
	if r.has("entry") and def.kind != &"restaurant":
		r.error("entry", "only applies to restaurant buildings")
	def._read_seats(r)
	if def.kind == &"plot":
		def.plot_type = r.req_enum("plot_type", CropDef.PLOTS)
	elif r.has("plot_type"):
		r.error("plot_type", "only applies to plot buildings")
	var default_layer: StringName = &"building"
	if def.kind == &"plot":
		default_layer = &"ground"
	elif def.kind == &"pipe":
		default_layer = &"pipe"
	def._read_tail(r, default_layer)
	def.fixed = r.opt_bool("fixed", false)
	if def.kind == &"plot" and def.placement.layer != &"ground":
		r.error("layer", "a plot must be on the ground layer")
	return def


## Reads [member seat_kind] and [member seat_tiles] (M1-10): seating buildings
## need both, one tile per seat, each inside the footprint; other kinds reject them.
func _read_seats(r: ContentEntryReader) -> void:
	if kind == &"seating":
		seat_kind = r.req_enum("seat_kind", SEAT_KINDS)
		for o: ContentEntryReader in r.objects("seat_tiles", true):
			var at: PackedInt32Array = o.int_list("at", 2, true, 0, 63)
			o.finish()
			if at.size() == 2:
				var cell: Vector2i = Vector2i(at[0], at[1])
				if cell.x >= size.x or cell.y >= size.y:
					r.error("seat_tiles[%d].at" % seat_tiles.size(), "must lie inside the %dx%d footprint" % [size.x, size.y])
				seat_tiles.append(cell)
		if seat_tiles.size() != seats:
			r.error("seat_tiles", "must hold one tile per seat (%d), got %d" % [seats, seat_tiles.size()])
	else:
		for field: String in ["seat_kind", "seat_tiles"]:
			if r.has(field):
				r.error(field, "only applies to seating buildings")


## Reads [member throughput_per_min] and [member return_capacity] (M1-17) and rejects them on
## the kinds they don't apply to.
func _read_logistics(r: ContentEntryReader) -> void:
	if kind == &"export_dock":
		throughput_per_min = r.req_float("throughput_per_min", 0.001, 100000.0)
	elif r.has("throughput_per_min"):
		r.error("throughput_per_min", "only applies to the export dock")
	if kind == &"export_dock" or kind == &"import_hatch":
		return_capacity = r.req_int("return_capacity", 1, 100000)
	elif r.has("return_capacity"):
		r.error("return_capacity", "only applies to the export dock and the import hatch")


func _read_water(r: ContentEntryReader) -> void:
	if kind == &"container":
		volume_m3 = r.req_float("volume_m3", 0.0, 1000000.0, true)
		draw_lpm = r.req_float("draw_lpm", 0.0, 100000.0)
	if kind == &"water_source":
		supply_lpm = r.req_float("supply_lpm", 0.0, 100000.0, true)
		water = r.req_enum("water", WATER)
		if r.has("temp_c"):
			water_temp_c = r.req_float("temp_c", -5.0, 60.0)
	for field: String in ["volume_m3", "draw_lpm", "supply_lpm", "water", "temp_c"]:
		var allowed: bool = (kind == &"container" and field in ["volume_m3", "draw_lpm"]) \
				or (kind == &"water_source" and field in ["supply_lpm", "water", "temp_c"])
		if not allowed and r.data.has(field):
			r.has(field)
			r.error(field, "doesn't apply to a %s building" % kind)
