class_name PlacedStructure
extends RefCounted
## One structure on a [WorldGrid]: a placed building or machine, a pipe tile, or
## a painted area (a field or a paddy). It covers the rectangle
## [member origin] + [member size] on one [member layer].
##
## [member size] is the footprint already rotated (for a painted area, the
## painted rectangle). It is saved as placed, so a later change to the
## definition's size never moves or overlaps existing structures.

## The structure's entity id ([member SimWorld.entities]; its kind is [member def_id]).
var id: int = 0
## Id of its [PlaceableDef] (a machine or a building).
var def_id: StringName = &""
## Min corner of the footprint, in tiles.
var origin: Vector2i = Vector2i.ZERO
## Footprint after rotation, in tiles.
var size: Vector2i = Vector2i.ONE
## Quarter turns clockwise seen from above, 0 to 3 (see [method WorldGrid.rotate_offset]).
var rotation: int = 0
## The [enum WorldGrid.Layer] it occupies.
var layer: int = WorldGrid.Layer.BUILDING
## Id of the interior map this building opens into (a restaurant exterior), or
## [code]&""[/code]. The interior map itself is created by M1-09.
var interior_map_id: StringName = &""
## Coins the player paid for it (0 for pieces that came with the game); a refund
## is a fraction of this ([RemoveStructureCommand]). Saves without it read 0.
var paid: int = 0


## The tiles it covers.
func rect() -> Rect2i:
	return Rect2i(origin, size)


## JSON-safe form (see [method SimWorld.to_dict]).
func to_dict() -> Dictionary:
	var out: Dictionary = {
		"id": id,
		"def": String(def_id),
		"origin": [origin.x, origin.y],
		"size": [size.x, size.y],
		"rotation": rotation,
		"layer": String(WorldGrid.LAYER_NAMES[layer]),
	}
	if not interior_map_id.is_empty():
		out["interior_map"] = String(interior_map_id)
	if paid > 0:
		out["paid"] = paid
	return out


## Rebuilds a structure from [method to_dict] output.
static func from_dict(data: Dictionary) -> PlacedStructure:
	var s: PlacedStructure = PlacedStructure.new()
	s.id = DataRead.as_int(data.get("id"))
	s.def_id = DataRead.as_string_name(data.get("def"))
	s.origin = _vec(data.get("origin"), Vector2i.ZERO)
	s.size = _vec(data.get("size"), Vector2i.ONE)
	s.rotation = posmod(DataRead.as_int(data.get("rotation")), 4)
	s.layer = maxi(WorldGrid.LAYER_NAMES.find(DataRead.as_string_name(data.get("layer"))), 0)
	s.interior_map_id = DataRead.as_string_name(data.get("interior_map"))
	s.paid = maxi(DataRead.as_int(data.get("paid")), 0)
	return s


static func _vec(value: Variant, fallback: Vector2i) -> Vector2i:
	var items: Array = DataRead.as_array(value)
	if items.size() != 2:
		return fallback
	return Vector2i(DataRead.as_int(items[0]), DataRead.as_int(items[1]))
