class_name FeedTankCommand
extends TankCommand
## Manual feeding (GDD §6, rung 1): puts feed into a stocked tank's hopper, taken
## from the farm's storage and loose crates on the tank's map.
## [codeblock]
## SimDriver.push_command(FeedTankCommand.new(&"farm", tank_id))       # fill the hopper
## SimDriver.push_command(FeedTankCommand.new(&"farm", tank_id, 10))   # 10 units
## [/codeblock]
## The feed is the species' feed item. It has to be in storage already: order it
## with [BuyFromSupplierCommand] (M1-12) or make it. With less feed in stock than
## the hopper has room for, it adds what there is. Pushes [code]fed[/code] and
## [code]items_taken[/code]. M1-06 turns this into an Owner job that walks to the shelf.

## Feed units to add; 0 fills the hopper.
var amount: int = 0


## A command feeding tank [param p_tank] on [param p_map] ([param p_amount] 0 = fill).
func _init(p_map: StringName = &"", p_tank: int = EntityStore.NONE, p_amount: int = 0) -> void:
	map_id = p_map
	tank_id = p_tank
	amount = p_amount


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"feed_tank"


## The feed item of the tank's species, or empty.
func feed_item(world: SimWorld) -> StringName:
	var t: TankState = tank_view(world)
	if t == null or not t.is_stocked():
		return &""
	var sp: SpeciesDef = world.content.species(t.cohort.species)
	return sp.feed_item if sp != null else &""


## Units of the feed in the storages and loose crates of the tank's map.
func in_stock(world: SimWorld) -> int:
	var item: StringName = feed_item(world)
	var n: int = 0
	for b: ItemBuffer in _sources(world):
		n += Inventory.count(world, b, item)
	return n


## The feed units this command would add now: the hopper's room (or [member amount])
## limited by the stock.
func units(world: SimWorld) -> int:
	var t: TankState = tank_view(world)
	if t == null:
		return 0
	var space: int = floori(LivestockSystem.of(world).feed_space(world, t))
	var wanted: int = space if amount <= 0 else mini(amount, space)
	return mini(wanted, in_stock(world))


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = check_tank(world)
	if not reason.is_empty():
		return reason
	if amount < 0:
		return "Invalid amount %d" % amount
	var t: TankState = tank_view(world)
	if not t.is_stocked():
		return "The tank is empty"
	var item: StringName = feed_item(world)
	if item.is_empty():
		return "These fish need no feed"
	var space: int = floori(LivestockSystem.of(world).feed_space(world, t))
	if space <= 0:
		return "The feed hopper is full"
	if in_stock(world) <= 0:
		return "No %s in storage (order some from the supplier)" % item
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var item: StringName = feed_item(world)
	var left: int = units(world)
	var taken: int = 0
	for b: ItemBuffer in _sources(world):
		if left <= 0:
			break
		for stack: ItemStack in Inventory.take(world, b, item, left):
			left -= stack.qty
			taken += stack.qty
	LivestockSystem.of(world).add_feed(world, tank_state(world).id, float(taken))


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	var args: Dictionary = tank_args()
	args["amount"] = amount
	return args


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	read_tank_args(args)
	amount = DataRead.as_int(args.get("amount"))


## Storage buildings first, then loose crates, of the tank's map.
func _sources(world: SimWorld) -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	var storage: StorageSystem = StorageSystem.of(world)
	if storage != null:
		out.append_array(storage.stores_on(map_id))
		out.append_array(storage.loose_on(map_id))
	return out
