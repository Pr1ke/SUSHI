class_name MachineDef
extends ContentDef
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

## Build-menu categories (M1-13).
const CATEGORIES: Array[StringName] = [&"farm", &"water", &"restaurant", &"decor"]

## Display name (English).
var name: String = ""
## One of [constant CATEGORIES].
var category: StringName = &"farm"
## Footprint in tiles (width, depth) before rotation. 1 × 1 when the data
## doesn't say (CONTENT gives no sizes for kitchen stations yet).
var size: Vector2i = Vector2i(1, 1)
## The recipes and dishes it makes: [code]&""[/code] for machines without recipes.
var recipe_group: StringName = &""
## Game minutes per batch. Required (> 0) when [member recipe_group] is set.
var minutes: float = 0.0
## True when it needs a worker to run (CONTENT "Op").
var needs_operator: bool = false
## Coins per game hour while running (D6). 0 when the data doesn't say.
var running_cost_per_hour: int = 0
## Purchase price in coins, or -1 when it has no price yet (not buildable).
var cost: int = -1
## [code]&"start"[/code] or the research node that unlocks it.
var unlock: StringName = &"start"


## True when it has a purchase price.
func has_cost() -> bool:
	return cost >= 0


## Reads an entry of [code]machines.json[/code].
static func read(r: ContentEntryReader) -> MachineDef:
	var def: MachineDef = MachineDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.category = r.req_enum("category", CATEGORIES)
	def.size = r.opt_size("size", Vector2i(1, 1))
	def.recipe_group = r.opt_key("recipe_group")
	def.minutes = r.opt_float("minutes", 0.0, 0.0)
	if not def.recipe_group.is_empty() and def.minutes <= 0.0:
		r.error("minutes", "must be > 0 for a machine with a recipe_group")
	def.needs_operator = r.req_bool("needs_operator")
	def.running_cost_per_hour = r.opt_int("running_cost_per_hour", 0, 0)
	def.cost = r.opt_int("cost", -1, 0)
	def.unlock = r.req_unlock()
	return def
