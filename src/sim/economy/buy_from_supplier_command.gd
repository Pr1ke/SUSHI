class_name BuyFromSupplierCommand
extends SimCommand
## Orders [member qty] units of [member item] from the supplier (GDD §12). The
## coins are paid now; a van brings the goods after the lead time, to the import
## hatch (ingredients) or the farm's storage (feed), see [SupplierSystem].
## [codeblock]
## SimDriver.push_command(BuyFromSupplierCommand.new(&"feed_pellet", 40))
## [/codeblock]
## Blocked at the Co-op's credit limit ([method WalletSystem.purchase_block]).
## Pushes [code]supplier_dispatched[/code] and [code]coins_changed[/code]
## (category [code]supplier[/code]).

## Item id; it must be in [code]data/supplier.json[/code].
var item: StringName = &""
## Units, 1 to [member BalanceDef.supplier_max_units].
var qty: int = 0
## After [method apply]: the new order's entity id. Not serialized.
var placed_id: int = EntityStore.NONE


## An order of [param p_qty] units of [param p_item].
func _init(p_item: StringName = &"", p_qty: int = 0) -> void:
	item = p_item
	qty = p_qty


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"buy_from_supplier"


## The price of the order in coins (0 for an item the supplier doesn't sell).
func cost(world: SimWorld) -> int:
	return maxi(world.content.supplier_price(item), 0) * maxi(qty, 0)


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	if SupplierSystem.of(world) == null:
		return "This world has no supplier"
	if world.content.supplier_offer(item) == null:
		return "The supplier doesn't sell \"%s\"" % item
	var most: int = world.content.balance().supplier_max_units
	if qty < 1 or qty > most:
		return "An order holds 1 to %d units" % most
	return WalletSystem.purchase_block(world, cost(world))


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var price: int = cost(world)
	WalletSystem.spend(world, price, type_id())
	placed_id = SupplierSystem.of(world).place_order(world, item, qty, price).id


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"item": String(item), "qty": qty}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	item = DataRead.as_string_name(args.get("item"))
	qty = DataRead.as_int(args.get("qty"))
