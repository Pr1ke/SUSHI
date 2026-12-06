class_name DecorDef
extends ContentDef
## A decor item (GDD §9.6, ART §11). File: [code]data/decor.json[/code]
## (empty until M3: CONTENT has no decor rows yet).

## Where a decor item goes.
const SLOTS: Array[StringName] = [&"wall", &"floor", &"table", &"lighting", &"sign"]

## Display name (English).
var name: String = ""
## The style it belongs to.
var style: StringName = &""
## One of [constant SLOTS].
var slot: StringName = &"floor"
## Beauty points it adds to ambience.
var beauty: int = 0
## Footprint in tiles before rotation; 1 × 1 when the data doesn't say.
var size: Vector2i = Vector2i(1, 1)
## Purchase price in coins.
var cost: int = 0
## [code]&"start"[/code] or the research node that unlocks it.
var unlock: StringName = &"start"


## Reads an entry of [code]decor.json[/code].
static func read(r: ContentEntryReader) -> DecorDef:
	var def: DecorDef = DecorDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.style = r.req_ref("style", &"styles")
	def.slot = r.req_enum("slot", SLOTS)
	def.beauty = r.req_int("beauty", 0)
	def.size = r.opt_size("size", Vector2i(1, 1))
	def.cost = r.req_int("cost", 0)
	def.unlock = r.req_unlock()
	return def
