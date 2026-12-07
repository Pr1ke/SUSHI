class_name FeedTankCommand
extends TankCommand
## Manual feeding (GDD §6, rung 1): puts feed into a stocked tank's hopper.
## [codeblock]
## SimDriver.push_command(FeedTankCommand.new(&"farm", tank_id))       # fill the hopper
## SimDriver.push_command(FeedTankCommand.new(&"farm", tank_id, 10))   # 10 units
## [/codeblock]
## PLACEHOLDER source: until storage (M1-05), jobs (M1-06) and supplier delivery
## (M1-12) exist, the feed is bought on the spot at the supplier price of the
## species' feed item. Pushes [code]fed[/code] and [code]coins_changed[/code].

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


## The feed units this command would add now.
func units(world: SimWorld) -> int:
	var t: TankState = tank_view(world)
	if t == null:
		return 0
	var space: int = floori(LivestockSystem.of(world).feed_space(world, t))
	return space if amount <= 0 else mini(amount, space)


## The coins it would cost now.
func cost(world: SimWorld) -> int:
	var t: TankState = tank_view(world)
	if t == null or not t.is_stocked():
		return 0
	var sp: SpeciesDef = world.content.species(t.cohort.species)
	var price: int = world.content.supplier_price(sp.feed_item) if sp != null else -1
	return maxi(price, 0) * units(world)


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
	var sp: SpeciesDef = world.content.species(t.cohort.species)
	if sp == null or sp.feed_item.is_empty():
		return "These fish need no feed"
	if world.content.supplier_price(sp.feed_item) < 0:
		return "The supplier doesn't sell %s" % sp.feed_item
	if units(world) <= 0:
		return "The feed hopper is full"
	if not WalletSystem.can_afford(world, cost(world)):
		return "Not enough coins (%d needed)" % cost(world)
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var price: int = cost(world)
	var t: TankState = tank_state(world)
	LivestockSystem.of(world).add_feed(world, t.id, float(units(world)))
	WalletSystem.spend(world, price, type_id())


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	var args: Dictionary = tank_args()
	args["amount"] = amount
	return args


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	read_tank_args(args)
	amount = DataRead.as_int(args.get("amount"))
