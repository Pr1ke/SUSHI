class_name MachineDef
extends PlaceableDef
## A machine or kitchen station that runs recipes or makes dishes (CONTENT §4,
## §5). File: [code]data/machines.json[/code].
## [codeblock]
## {"id": "rice_mill", "name": "Rice mill", "category": "farm", "size": [2, 2],
##  "recipe_group": "rice_mill", "minutes": 30, "needs_operator": true,
##  "running_cost_per_hour": 20, "cost": 3000, "unlock": "start"}
## [/codeblock]
## It runs every recipe whose [member RecipeDef.group] equals its
## [member recipe_group], and makes every dish whose [member DishDef.station]
## equals it. CONTENT gives one time per machine, so [member minutes] is the time
## of one batch whatever the recipe (one fish, one plate, one milling).
## Name, category, size, prices, unlock and placement come from [PlaceableDef].

## Build-menu categories (M1-13).
const CATEGORIES: Array[StringName] = [&"farm", &"water", &"restaurant", &"decor"]

## The recipes and dishes it makes: [code]&""[/code] for machines without recipes.
var recipe_group: StringName = &""
## Game minutes per batch. Required (> 0) when [member recipe_group] is set.
var minutes: float = 0.0
## True when it needs a worker to run (CONTENT "Op").
var needs_operator: bool = false
## Crates of input it may hold (1..20); 4 when the data doesn't say (M1-08).
var input_crates: int = 4
## Crates of output it may hold before it stops (1..20); 4 when the data doesn't
## say (M1-08).
var output_crates: int = 4


## Reads an entry of [code]machines.json[/code].
static func read(r: ContentEntryReader) -> MachineDef:
	var def: MachineDef = MachineDef.new()
	def._read_head(r)
	def.recipe_group = r.opt_key("recipe_group")
	def.minutes = r.opt_float("minutes", 0.0, 0.0)
	if not def.recipe_group.is_empty() and def.minutes <= 0.0:
		r.error("minutes", "must be > 0 for a machine with a recipe_group")
	def.needs_operator = r.req_bool("needs_operator")
	def.input_crates = r.opt_int("input_crates", 4, 1, 20)
	def.output_crates = r.opt_int("output_crates", 4, 1, 20)
	def._read_tail(r)
	return def
