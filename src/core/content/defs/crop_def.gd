class_name CropDef
extends ContentDef
## A crop (CONTENT §3). File: [code]data/crops.json[/code].
## [codeblock]
## {"id": "cucumber", "name": "Cucumber", "plots": ["field"], "water": "moist",
##  "grow_days": 1, "yield_item": "cucumber", "yield_per_tile": 4,
##  "regrows": true, "max_harvests": 3, "fertility_cost": 10, "unlock": "start"}
## [/codeblock]

## Plot types a crop can grow on (GDD §8.3).
const PLOTS: Array[StringName] = [&"field", &"paddy", &"orchard", &"stream_bed", &"sea_lines",
		&"herb_box", &"hill_rows"]
## Water needs (CONTENT §3 "Water").
const WATER: Array[StringName] = [&"flooded_fresh", &"moist", &"dry", &"sea", &"flowing_fresh"]

## Display name (English).
var name: String = ""
## Plot types it can be planted on (at least one of [constant PLOTS]).
var plots: Array[StringName] = []
## One of [constant WATER].
var water: StringName = &"moist"
## Bonus from nutrient-rich water (rice: 0.25 for +25%). 0 when none.
var nutrient_bonus: float = 0.0
## Game days from planting to mature, at good conditions.
var grow_days: float = 1.0
## The item a harvest gives.
var yield_item: StringName = &""
## Units of [member yield_item] per tile per harvest (before fertility effects).
var yield_per_tile: int = 1
## True when the plant stays after a harvest and fruits again.
var regrows: bool = false
## Harvests before a regrowing plant is spent (cucumber: 3). 0 means no limit;
## always 0 when [member regrows] is false (one harvest).
var max_harvests: int = 0
## Fertility lost per harvest (CONTENT §3: 10, rice 6).
var fertility_cost: int = 0
## [code]&"start"[/code] or the research node that unlocks it.
var unlock: StringName = &"start"


## Reads an entry of [code]crops.json[/code].
static func read(r: ContentEntryReader) -> CropDef:
	var def: CropDef = CropDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.plots = r.enum_list("plots", PLOTS, true)
	def.water = r.req_enum("water", WATER)
	def.nutrient_bonus = r.opt_float("nutrient_bonus", 0.0, 0.0, 10.0)
	def.grow_days = r.req_float("grow_days", 0.0, 365.0, true)
	def.yield_item = r.req_ref("yield_item", &"items")
	def.yield_per_tile = r.req_int("yield_per_tile", 1)
	def.regrows = r.req_bool("regrows")
	def.max_harvests = r.opt_int("max_harvests", 0, 0)
	if def.max_harvests > 0 and not def.regrows:
		r.error("max_harvests", "only applies to crops that regrow")
	def.fertility_cost = r.req_int("fertility_cost", 0, 100)
	def.unlock = r.req_unlock()
	return def
