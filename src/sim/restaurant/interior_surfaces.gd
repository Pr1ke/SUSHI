class_name InteriorSurfaces
extends RefCounted
## The painted floor and wall styles of one interior map (GDD §9.1): one byte
## per tile, an index into [member ids]. Index 0 is "unpainted": the tile shows
## the default style of its kind ([method ContentDB.default_surface]).
## [codeblock]
## var s: InteriorSurfaces = RestaurantSystem.of(world).restaurant(&"shack").surfaces
## s.painted_at(Vector2i(3, 2))      # &"stone_tiles", or &"" when unpainted
## [/codeblock]
## Which tiles a style may cover (floor styles on floor tiles, wall styles on
## wall tiles) is decided by [RestaurantSystem.paint_surface]; this class only
## stores. Saved as the id list plus run-length tiles ([method WorldGrid.encode_runs]).

## Map size in tiles.
var size: Vector2i = Vector2i.ZERO
## Surface ids by index; [code]ids[0][/code] is always [code]&""[/code].
var ids: Array[StringName] = [&""]
## One index into [member ids] per tile, row-major.
var tiles: PackedByteArray = PackedByteArray()


## An unpainted layer for a map of [param p_size] tiles.
func _init(p_size: Vector2i = Vector2i.ZERO) -> void:
	size = p_size
	tiles.resize(maxi(size.x * size.y, 0))


## The style painted on [param cell], or [code]&""[/code] (unpainted, or off the map).
func painted_at(cell: Vector2i) -> StringName:
	if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.y:
		return &""
	return ids[tiles[cell.y * size.x + cell.x]]


## Paints [param surface_id] on [param cell] ([code]&""[/code] clears it).
func paint(cell: Vector2i, surface_id: StringName) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.y:
		return
	var index: int = ids.find(surface_id)
	if index < 0:
		ids.append(surface_id)
		index = ids.size() - 1
	tiles[cell.y * size.x + cell.x] = index


## Number of tiles painted with [param surface_id].
func count(surface_id: StringName) -> int:
	var index: int = ids.find(surface_id)
	return tiles.count(index) if index >= 0 else 0


## JSON-safe form.
func to_dict() -> Dictionary:
	var names: Array = []
	for id: StringName in ids:
		names.append(String(id))
	return {"size": [size.x, size.y], "ids": names, "tiles": WorldGrid.encode_runs(tiles)}


## Rebuilds a layer from [method to_dict] output.
static func from_dict(data: Dictionary) -> InteriorSurfaces:
	var size_list: Array = DataRead.as_array(data.get("size"))
	var s: InteriorSurfaces = InteriorSurfaces.new()
	if size_list.size() == 2:
		s = InteriorSurfaces.new(Vector2i(DataRead.as_int(size_list[0]), DataRead.as_int(size_list[1])))
	var names: Array[StringName] = []
	for value: Variant in DataRead.as_array(data.get("ids")):
		names.append(DataRead.as_string_name(value))
	if names.is_empty():
		names.append(&"")
	s.ids = names
	var loaded: PackedByteArray = WorldGrid.decode_runs(DataRead.as_array(data.get("tiles")))
	if loaded.size() == s.tiles.size():
		s.tiles = loaded
	return s
