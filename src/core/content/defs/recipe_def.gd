class_name RecipeDef
extends ContentDef
## A processing recipe: items in, items out (CONTENT §4, §5). File:
## [code]data/recipes.json[/code].
## [codeblock]
## {"id": "fillet_salmon", "name": "Fillet salmon", "group": "fillet",
##  "inputs": [{"item": "salmon", "qty": 1}],
##  "outputs": [{"item": "salmon_portion", "qty": 12}, {"item": "fish_scraps", "qty": 2},
##              {"item": "salmon_roe", "qty": 3, "chance": 0.3}]}
## [/codeblock]
## The time comes from the machine that runs it ([member MachineDef.minutes]).

## Display name (English), shown in the recipe selector.
var name: String = ""
## Machines with this [member MachineDef.recipe_group] run it.
var group: StringName = &""
## Consumed per batch (at least one).
var inputs: Array[ItemAmount] = []
## Produced per batch (at least one). An output with a [member ItemAmount.chance]
## below 1 only appears that often (roll it with [code]world.rng()[/code]).
var outputs: Array[ItemAmount] = []


## Units of [param item_id] produced per batch when every chance succeeds (0 if none).
func output_qty(item_id: StringName) -> int:
	var total: int = 0
	for amount: ItemAmount in outputs:
		if amount.item == item_id:
			total += amount.qty
	return total


## Units of [param item_id] consumed per batch (0 if none).
func input_qty(item_id: StringName) -> int:
	var total: int = 0
	for amount: ItemAmount in inputs:
		if amount.item == item_id:
			total += amount.qty
	return total


## Reads an entry of [code]recipes.json[/code].
static func read(r: ContentEntryReader) -> RecipeDef:
	var def: RecipeDef = RecipeDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.group = r.req_key("group")
	def.inputs = ItemAmount.read_list(r, "inputs", true, false)
	def.outputs = ItemAmount.read_list(r, "outputs", true, true)
	return def
