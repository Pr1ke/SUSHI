@abstract
class_name PlaceableDef
extends ContentDef
## Base of the definitions the player can place on a map: [MachineDef] and
## [BuildingDef]. Look one up by id with [method ContentDB.placeable] (ids are
## unique across both tables).
##
## [member size], [member cost] and [member unlock] drive placement
## ([PlaceStructureCommand]); [member placement] says which layer, terrain and
## stacking rules apply ([PlacementSpec]).

## Display name (English).
var name: String = ""
## Build-menu category, one of [constant MachineDef.CATEGORIES].
var category: StringName = &"farm"
## Footprint in tiles (width, depth) before rotation; 1 × 1 when the data
## doesn't say.
var size: Vector2i = Vector2i(1, 1)
## Purchase price in coins, or -1 when it has no price yet (not buildable).
## For paintable definitions ([method is_paintable]) the price is per tile.
var cost: int = -1
## Coins per game hour while running (D6). 0 when the data doesn't say.
var running_cost_per_hour: int = 0
## [code]&"start"[/code] or the research node that unlocks it.
var unlock: StringName = &"start"
## Layer, terrain and stacking rules.
var placement: PlacementSpec = PlacementSpec.make(&"building", PlacementSpec.DEFAULT_TERRAIN)


## True when it has a purchase price.
func has_cost() -> bool:
	return cost >= 0


## True when it is painted as an area of any size ([PaintAreaCommand]) instead
## of being placed with a fixed footprint.
func is_paintable() -> bool:
	return false


## Reads the fields every placeable shares: name, category and size.
func _read_head(r: ContentEntryReader) -> void:
	id = r.id
	name = r.req_string("name")
	category = r.req_enum("category", MachineDef.CATEGORIES)
	size = r.opt_size("size", Vector2i(1, 1))


## Reads the shared tail: prices, unlock and placement.
func _read_tail(r: ContentEntryReader, default_layer: StringName = &"building") -> void:
	running_cost_per_hour = r.opt_int("running_cost_per_hour", 0, 0)
	cost = r.opt_int("cost", -1, 0)
	unlock = r.req_unlock()
	placement = PlacementSpec.read(r, default_layer)
