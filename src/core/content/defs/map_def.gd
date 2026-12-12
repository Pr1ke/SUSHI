class_name MapDef
extends ContentDef
## A hand-authored map: its terrain as text rows, its land plots and what a new
## game starts with. File: [code]data/map.json[/code], one entry per map.
## [codeblock]
## {"id": "farm", "name": "Shiokaze farm", "kind": "outdoor", "size": [256, 256],
##  "plot_size": 32, "start": true, "start_focus": [64, 120],
##  "legend": {"~": "sea", "-": "shallow", ":": "sand", ".": "land", "^": "rock", "#": "road"},
##  "zones": [{"id": "town", "rect": [60, 160, 90, 80]}],
##  "start_owned_plots": [[1, 3], [2, 3]],
##  "start_structures": [{"def": "well_pump", "at": [62, 126]}],
##  "start_areas": [{"def": "field_plot", "rect": [64, 128, 6, 6]}],
##  "start_surfaces": [{"surface": "stone_tiles", "rect": [1, 1, 14, 4]}],   # interiors only
##  "rows": ["~~~~--::....", ...]}
## [/codeblock]
## [code]rows[/code] has one string per tile row (y from north to south), one
## character per tile (x from west to east), mapped through [code]legend[/code]
## to [constant WorldGrid.TERRAIN_NAMES]. [NewGame] builds a [WorldGrid] from
## every map marked [code]start[/code].

## Largest map edge in tiles.
const MAX_SIDE: int = 1024

## Display name (English).
var name: String = ""
## [constant WorldGrid.KIND_OUTDOOR] or [constant WorldGrid.KIND_INTERIOR].
var kind: StringName = WorldGrid.KIND_OUTDOOR
## Size in tiles.
var size: Vector2i = Vector2i.ONE
## Land plot edge in tiles; 0 when the map isn't sold in plots.
var plot_size: int = 0
## True when a new game creates this map.
var start: bool = false
## Tile the camera looks at first.
var start_focus: Vector2i = Vector2i.ZERO
## Tile where staff appear and leave (M1-06); start_focus when absent.
var staff_entrance: Vector2i = Vector2i(-1, -1)
## Terrain, row-major, one [enum WorldGrid.Terrain] value per tile.
var terrain: PackedByteArray = PackedByteArray()
## Named areas (GDD §7 zones), zone id → rect. Informational for now.
var zones: Dictionary[StringName, Rect2i] = {}
## Plots the player owns at the start.
var start_owned_plots: Array[Vector2i] = []
## Structures placed at the start, in order.
var start_structures: Array[MapPlacement] = []
## Areas painted at the start, in order.
var start_areas: Array[MapPlacement] = []
## Interior maps: floor and wall styles painted at the start, in order (later
## entries paint over earlier ones). Ids of [SurfaceDef]s, one per rect in
## [member start_surface_rects]. Tiles no entry covers show the default style.
var start_surface_ids: Array[StringName] = []
## The rects of [member start_surface_ids], same order.
var start_surface_rects: Array[Rect2i] = []


## Reads an entry of [code]map.json[/code].
static func read(r: ContentEntryReader) -> MapDef:
	var def: MapDef = MapDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.kind = r.req_enum("kind", WorldGrid.KINDS)
	def.size = r.opt_size("size", Vector2i.ONE, MAX_SIDE)
	if not r.has("size"):
		r.error("size", "missing required field")
	def.plot_size = r.opt_int("plot_size", 0, 0, MAX_SIDE)
	if def.kind == WorldGrid.KIND_INTERIOR and def.plot_size > 0:
		r.error("plot_size", "interior maps have no land plots")
	def.start = r.opt_bool("start", false)
	var focus: PackedInt32Array = r.int_list("start_focus", 2, false)
	if focus.size() == 2:
		def.start_focus = Vector2i(focus[0], focus[1])
	var entrance: PackedInt32Array = r.int_list("staff_entrance", 2, false)
	if entrance.size() == 2:
		def.staff_entrance = Vector2i(entrance[0], entrance[1])
	else:
		def.staff_entrance = def.start_focus
	def._read_zones(r)
	def._read_plots(r)
	for sub: ContentEntryReader in r.objects("start_structures", false):
		def.start_structures.append(MapPlacement.read(sub, false))
	for sub: ContentEntryReader in r.objects("start_areas", false):
		def.start_areas.append(MapPlacement.read(sub, true))
	def._read_surfaces(r)
	def._read_terrain(r)
	return def


func _read_surfaces(r: ContentEntryReader) -> void:
	var subs: Array[ContentEntryReader] = r.objects("start_surfaces", false)
	if not subs.is_empty() and kind != WorldGrid.KIND_INTERIOR:
		r.error("start_surfaces", "only interior maps have floor and wall styles")
		return
	for sub: ContentEntryReader in subs:
		var surface_id: StringName = sub.req_ref("surface", &"surfaces")
		var rect: PackedInt32Array = sub.int_list("rect", 4, true)
		sub.finish()
		if not surface_id.is_empty() and rect.size() == 4:
			start_surface_ids.append(surface_id)
			start_surface_rects.append(Rect2i(rect[0], rect[1], rect[2], rect[3]))


func _read_zones(r: ContentEntryReader) -> void:
	for sub: ContentEntryReader in r.objects("zones", false):
		var zone_id: StringName = sub.req_key("id")
		var rect: PackedInt32Array = sub.int_list("rect", 4, true)
		sub.finish()
		if not zone_id.is_empty() and rect.size() == 4:
			zones[zone_id] = Rect2i(rect[0], rect[1], rect[2], rect[3])


func _read_plots(r: ContentEntryReader) -> void:
	if not r.has("start_owned_plots"):
		return
	var items: Array = DataRead.as_array(r.data["start_owned_plots"])
	if plot_size <= 0 and not items.is_empty():
		r.error("start_owned_plots", "the map has no land plots (plot_size 0)")
		return
	var plots: Vector2i = Vector2i(ceili(float(size.x) / maxi(plot_size, 1)), ceili(float(size.y) / maxi(plot_size, 1)))
	for i: int in items.size():
		var pair: Array = DataRead.as_array(items[i])
		var plot: Vector2i = Vector2i(-1, -1)
		if pair.size() == 2 and typeof(pair[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(pair[1]) in [TYPE_INT, TYPE_FLOAT]:
			plot = Vector2i(DataRead.as_int(pair[0]), DataRead.as_int(pair[1]))
		if plot.x < 0 or plot.y < 0 or plot.x >= plots.x or plot.y >= plots.y:
			r.error("start_owned_plots[%d]" % i, "expected a plot [x, y] inside %dx%d plots, got %s"
					% [plots.x, plots.y, ("[%d, %d]" % [plot.x, plot.y]) if plot != Vector2i(-1, -1) else ContentText.describe(items[i])])
			continue
		if not start_owned_plots.has(plot):
			start_owned_plots.append(plot)


func _read_terrain(r: ContentEntryReader) -> void:
	# ASCII code -> terrain value, -1 for characters not in the legend.
	var legend: PackedInt32Array = PackedInt32Array()
	legend.resize(128)
	legend.fill(-1)
	var legend_reader: ContentEntryReader = r.object("legend", true)
	if legend_reader != null:
		for key: Variant in legend_reader.data:
			var symbol: String = str(key)
			var value: StringName = legend_reader.req_enum(symbol, WorldGrid.TERRAIN_NAMES)
			if symbol.length() != 1 or symbol.unicode_at(0) >= 128:
				legend_reader.error(symbol, "legend keys must be one ASCII character")
			elif not value.is_empty():
				legend[symbol.unicode_at(0)] = WorldGrid.terrain_from_name(value)
	var rows: PackedStringArray = r.string_list("rows", true)
	if rows.size() != size.y:
		r.error("rows", "expected %d rows (the map height), got %d" % [size.y, rows.size()])
		return
	terrain.resize(size.x * size.y)
	for y: int in rows.size():
		var bytes: PackedByteArray = rows[y].to_utf8_buffer()
		if rows[y].length() != size.x or bytes.size() != size.x:
			r.error("rows[%d]" % y, "expected %d ASCII characters (the map width), got %d" % [size.x, rows[y].length()])
			return
		for x: int in size.x:
			var value: int = legend[bytes[x]] if bytes[x] < 128 else -1
			if value < 0:
				r.error("rows[%d]" % y, "character %s at x %d is not in the legend"
						% [ContentText.describe(rows[y].substr(x, 1)), x])
				return
			terrain[y * size.x + x] = value
