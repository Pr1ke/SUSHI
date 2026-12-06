class_name ItemAmount
extends RefCounted
## A quantity of one item in a recipe, a dish or a by-product list:
## [code]{"item": "salmon_portion", "qty": 12}[/code], optionally with a
## [code]"chance"[/code] (0..1) for outputs that only sometimes appear
## ("30% of fish give 3 roe" is [code]{"item": "salmon_roe", "qty": 3, "chance": 0.3}[/code]).

## The item id (an [ItemDef]).
var item: StringName = &""
## How many, at least 1. [code]qty[/code] in the data; 1 when left out.
var qty: int = 1
## Probability (0 excluded, 1 included) that this amount appears at all; 1 when left out.
var chance: float = 1.0


## Reads one amount. [param allow_chance] permits the [code]chance[/code] field
## (recipe outputs only).
static func read(r: ContentEntryReader, allow_chance: bool) -> ItemAmount:
	var amount: ItemAmount = ItemAmount.new()
	amount.item = r.req_ref("item", &"items")
	amount.qty = r.opt_int("qty", 1, 1)
	if allow_chance:
		amount.chance = r.opt_float("chance", 1.0, 0.0, 1.0, true)
	r.finish()
	return amount


## Reads the list [param field] of [param r] (required lists need one entry).
static func read_list(r: ContentEntryReader, field: String, required: bool, allow_chance: bool) -> Array[ItemAmount]:
	var out: Array[ItemAmount] = []
	for child: ContentEntryReader in r.objects(field, required):
		out.append(read(child, allow_chance))
	return out
