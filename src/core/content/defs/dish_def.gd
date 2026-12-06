class_name DishDef
extends ContentDef
## A dish: one plate (2 pieces of nigiri, 6 pieces of maki) (CONTENT §7). File:
## [code]data/dishes.json[/code].
## [codeblock]
## {"id": "salmon_nigiri", "name": "Salmon nigiri",
##  "ingredients": [{"item": "salmon_portion", "qty": 1}, {"item": "shari", "qty": 1}],
##  "station": "nigiri", "base_price": 240, "tags": ["raw", "popular", "kid"], "unlock": "start"}
## [/codeblock]

## Display name (English).
var name: String = ""
## Used per plate. One portion of an ingredient is what one plate uses.
var ingredients: Array[ItemAmount] = []
## Made by machines whose [member MachineDef.recipe_group] equals this.
var station: StringName = &""
## Suggested price of one plate, in coins.
var base_price: int = 0
## Free-form tags matched by customer likes and styles (raw, cooked, kid...).
var tags: Array[StringName] = []
## [code]&"start"[/code] or the research node that unlocks it.
var unlock: StringName = &"start"


## True when the dish has [param tag].
func has_tag(tag: StringName) -> bool:
	return tags.has(tag)


## Reads an entry of [code]dishes.json[/code].
static func read(r: ContentEntryReader) -> DishDef:
	var def: DishDef = DishDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.ingredients = ItemAmount.read_list(r, "ingredients", true, false)
	def.station = r.req_key("station")
	def.base_price = r.req_int("base_price", 0)
	def.tags = r.tag_list("tags")
	def.unlock = r.req_unlock()
	return def
