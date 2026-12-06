class_name SupplierDef
extends ContentDef
## An item the supplier always sells, at a fixed price (CONTENT §11). File:
## [code]data/supplier.json[/code]. The id is the item id:
## [code]{"id": "rice", "price": 12}[/code].
##
## Fry and seeds are not items: fry cost [member SpeciesDef.fry_cost] each and
## seeds cost [member BalanceDef.seed_price_per_tile] per tile.

## The item sold (the same as [member id]).
var item: StringName = &""
## Price per unit, in coins.
var price: int = 0


## Reads an entry of [code]supplier.json[/code]. Records the id as a reference
## to an item.
static func read(r: ContentEntryReader) -> SupplierDef:
	var def: SupplierDef = SupplierDef.new()
	def.id = r.id
	if not r.id.is_empty():
		def.item = r.req_ref("id", &"items")
	def.price = r.req_int("price", 1)
	return def
