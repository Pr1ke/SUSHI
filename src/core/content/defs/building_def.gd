class_name BuildingDef
extends ContentDef
## A placeable that runs no recipe: seating, storage, and later containers and
## water devices. File: [code]data/buildings.json[/code].
## [codeblock]
## {"id": "counter", "name": "Sushi counter", "kind": "seating", "category": "restaurant",
##  "seats": 4, "unlock": "start"}
## [/codeblock]

## What it is, so placement knows what entity to create. Extend this list when a
## new kind of building arrives.
const KINDS: Array[StringName] = [&"seating", &"storage"]
## Storage climates (GDD §8.5); [code]&""[/code] for non-storage buildings.
const STORAGE: Array[StringName] = [&"ambient", &"cold", &"freezer"]

## Display name (English).
var name: String = ""
## One of [constant KINDS].
var kind: StringName = &"seating"
## Build-menu category, one of [constant MachineDef.CATEGORIES].
var category: StringName = &"restaurant"
## Footprint in tiles before rotation; 1 × 1 when the data doesn't say.
var size: Vector2i = Vector2i(1, 1)
## Customer seats it provides (0 for non-seating).
var seats: int = 0
## Storage climate, one of [constant STORAGE]; required for [code]storage[/code] buildings.
var storage: StringName = &""
## Purchase price in coins, or -1 when it has no price yet (not buildable).
var cost: int = -1
## [code]&"start"[/code] or the research node that unlocks it.
var unlock: StringName = &"start"


## True when it has a purchase price.
func has_cost() -> bool:
	return cost >= 0


## Reads an entry of [code]buildings.json[/code].
static func read(r: ContentEntryReader) -> BuildingDef:
	var def: BuildingDef = BuildingDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.kind = r.req_enum("kind", KINDS)
	def.category = r.req_enum("category", MachineDef.CATEGORIES)
	def.size = r.opt_size("size", Vector2i(1, 1))
	def.seats = r.opt_int("seats", 0, 0, 64)
	if def.kind == &"seating" and def.seats <= 0:
		r.error("seats", "must be > 0 for a seating building")
	if def.kind == &"storage":
		def.storage = r.req_enum("storage", STORAGE)
	elif r.has("storage"):
		r.error("storage", "only applies to storage buildings")
	def.cost = r.opt_int("cost", -1, 0)
	def.unlock = r.req_unlock()
	return def
