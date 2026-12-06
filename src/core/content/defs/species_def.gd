class_name SpeciesDef
extends ContentDef
## A farmed species (CONTENT §2). File: [code]data/species.json[/code].
##
## Portions and by-products are not here: they are the outputs of the species'
## fillet recipe in [code]recipes.json[/code] (group [code]fillet[/code], input
## [member harvest_item]); see [method ContentDB.recipes_using].

## Water types a species can live in.
const WATER: Array[StringName] = [&"fresh", &"brackish", &"salt"]

## Display name (English), for example "Salmon".
var name: String = ""
## Japanese name in romaji, for example "sake". Empty when not given.
var name_jp: String = ""
## One of [constant WATER].
var water: StringName = &"salt"
## Lower end of the ideal temperature range, °C.
var temp_min: float = 0.0
## Upper end of the ideal temperature range, °C.
var temp_max: float = 0.0
## Game days from fry to market size at perfect conditions.
var grow_days: float = 1.0
## Fish per round tank (2 × 2), the reference container of CONTENT §2.
var tank_capacity: int = 1
## Weight of one fry when stocked, kg.
var fry_weight_kg: float = 0.0
## Weight of one fish at market size, kg. A fish stops growing there.
var market_weight_kg: float = 0.0
## The item a harvested fish becomes (for example the whole [code]salmon[/code]).
var harvest_item: StringName = &""
## The feed item eaten; [code]&""[/code] for species that need no feed.
var feed_item: StringName = &""
## Feed units per fish per game day.
var feed_per_day: float = 0.0
## Supplier price of one fry, in coins (CONTENT §11: "Fry cost in §2").
var fry_cost: int = 0
## Minimum dissolved oxygen, mg/L (salmon 7, most species 5).
var min_oxygen: float = 0.0
## Nutrients (waste, 0..100 scale) must stay below this.
var max_nutrients: float = 100.0
## [code]&"start"[/code] or the research node that unlocks it.
var unlock: StringName = &"start"


## Reads an entry of [code]species.json[/code].
static func read(r: ContentEntryReader) -> SpeciesDef:
	var def: SpeciesDef = SpeciesDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.name_jp = r.opt_string("name_jp")
	def.water = r.req_enum("water", WATER)
	def.temp_min = r.req_float("temp_min", -5.0, 40.0)
	def.temp_max = r.req_float("temp_max", -5.0, 40.0)
	if r.has("temp_min") and r.has("temp_max") and def.temp_max < def.temp_min:
		r.error("temp_max", "must be >= temp_min (%s)" % ContentText.format_number(def.temp_min))
	def.grow_days = r.req_float("grow_days", 0.0, 365.0, true)
	def.tank_capacity = r.req_int("tank_capacity", 1)
	def.fry_weight_kg = r.req_float("fry_weight_kg", 0.0, 1000.0, true)
	def.market_weight_kg = r.req_float("market_weight_kg", 0.0, 1000.0, true)
	if r.has("fry_weight_kg") and r.has("market_weight_kg") and def.market_weight_kg <= def.fry_weight_kg:
		r.error("market_weight_kg", "must be > fry_weight_kg (%s)" % ContentText.format_number(def.fry_weight_kg))
	def.harvest_item = r.req_ref("harvest_item", &"items")
	def.feed_item = r.opt_ref("feed_item", &"items")
	def.feed_per_day = r.opt_float("feed_per_day", 0.0, 0.0)
	if not def.feed_item.is_empty() and def.feed_per_day <= 0.0:
		r.error("feed_per_day", "must be > 0 when feed_item is set")
	def.fry_cost = r.req_int("fry_cost", 0)
	def.min_oxygen = r.req_float("min_oxygen", 0.0, 20.0)
	def.max_nutrients = r.req_float("max_nutrients", 0.0, 100.0, true)
	def.unlock = r.req_unlock()
	return def
