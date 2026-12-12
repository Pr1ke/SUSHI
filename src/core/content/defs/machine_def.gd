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
## Roles a machine's [member operator_role] may have: every staff role
## ([constant BalanceDef.WAGE_ROLES]) plus the machine runner [code]&"processor"[/code]
## (M1-11).
const OPERATOR_ROLES: Array[StringName] = [&"processor"]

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
## The staff role that runs it ([constant OPERATOR_ROLES]); [code]&"processor"[/code]
## when the data doesn't say (M1-11: the kitchen stations say [code]&"cook"[/code]).
var operator_role: StringName = &"processor"
## Game minutes of the operator's part of a batch (M1-11); [member minutes] when
## the data doesn't say. Must be > 0 and <= [member minutes].
var operator_minutes: float = 0.0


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
	def.operator_role = r.opt_key("operator_role")
	if def.operator_role.is_empty():
		def.operator_role = &"processor"
	elif def.operator_role != &"processor" and not BalanceDef.WAGE_ROLES.has(def.operator_role):
		r.error("operator_role", "must be one of: %s" % ", ".join(
				PackedStringArray(_operator_role_names())))
	def.operator_minutes = r.opt_float("operator_minutes", def.minutes, 0.0)
	if not def.recipe_group.is_empty():
		if def.operator_minutes <= 0.0:
			r.error("operator_minutes", "must be > 0 for a machine with a recipe_group")
		elif def.operator_minutes > def.minutes:
			r.error("operator_minutes", "must be <= minutes")
	def._read_tail(r)
	return def


## The valid [member operator_role] values, as strings.
static func _operator_role_names() -> Array[String]:
	var out: Array[String] = []
	for role: StringName in OPERATOR_ROLES:
		out.append(String(role))
	for role: StringName in BalanceDef.WAGE_ROLES:
		out.append(String(role))
	return out
