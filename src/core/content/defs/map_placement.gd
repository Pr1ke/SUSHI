class_name MapPlacement
extends RefCounted
## One starting structure or painted area of a [MapDef]:
## [codeblock]
## {"def": "round_tank", "at": [56, 112], "rotation": 0}
## {"def": "shack", "at": [80, 150], "interior_map": "shack"}
## {"def": "field_plot", "rect": [66, 124, 6, 6]}
## [/codeblock]
## The definition is checked against [method ContentDB.placeable] once every
## table is loaded ([ContentValidator]).

## Id of the [PlaceableDef].
var def_id: StringName = &""
## Min corner of the footprint (after rotation), in tiles.
var origin: Vector2i = Vector2i.ZERO
## For a painted area: its size. [constant Vector2i.ZERO] for a structure.
var area_size: Vector2i = Vector2i.ZERO
## Quarter turns clockwise, 0 to 3 (structures only).
var rotation: int = 0
## Interior map id linked to this building ([member PlacedStructure.interior_map_id]).
var interior_map: StringName = &""


## True for a painted area ([code]rect[/code]) rather than a structure ([code]at[/code]).
func is_area() -> bool:
	return area_size != Vector2i.ZERO


## Reads a starting structure ([param area] false) or area ([param area] true).
static func read(r: ContentEntryReader, area: bool) -> MapPlacement:
	var p: MapPlacement = MapPlacement.new()
	p.def_id = r.req_key("def")
	if area:
		var rect: PackedInt32Array = r.int_list("rect", 4, true)
		if rect.size() == 4:
			p.origin = Vector2i(rect[0], rect[1])
			p.area_size = Vector2i(maxi(rect[2], 1), maxi(rect[3], 1))
	else:
		var at: PackedInt32Array = r.int_list("at", 2, true)
		if at.size() == 2:
			p.origin = Vector2i(at[0], at[1])
		p.rotation = r.opt_int("rotation", 0, 0, 3)
		p.interior_map = r.opt_key("interior_map")
	r.finish()
	return p
