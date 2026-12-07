class_name StockFryCommand
extends TankCommand
## Buys [member count] fry of [member species] from the supplier
## ([member SpeciesDef.fry_cost] each) and stocks them into an empty tank (GDD §8.2).
## [codeblock]
## SimDriver.push_command(StockFryCommand.new(&"farm", tank_id, &"salmon", 20))
## [/codeblock]
## A tank holds one cohort, so it must be empty (harvest it first). Pushes
## [code]stocked[/code] and [code]coins_changed[/code].

## Species id.
var species: StringName = &""
## Fry to stock, 1 up to the tank's capacity for the species.
var count: int = 0


## A command stocking [param p_count] [param p_species] fry into tank [param p_tank] on [param p_map].
func _init(p_map: StringName = &"", p_tank: int = EntityStore.NONE, p_species: StringName = &"",
		p_count: int = 0) -> void:
	map_id = p_map
	tank_id = p_tank
	species = p_species
	count = p_count


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"stock_fry"


## The coins it costs.
func cost(world: SimWorld) -> int:
	var sp: SpeciesDef = world.content.species(species)
	return sp.fry_cost * count if sp != null else 0


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = check_tank(world)
	if not reason.is_empty():
		return reason
	var sp: SpeciesDef = world.content.species(species)
	if sp == null:
		return "Unknown species \"%s\"" % species
	if sp.unlock != &"start":
		return "%s is not unlocked yet" % sp.name
	var t: TankState = tank_view(world)
	if t.is_stocked():
		return "The tank already holds fish: harvest it first"
	var cap: int = LivestockSystem.of(world).capacity(world, t, species)
	if count < 1 or count > cap:
		return "Stock 1 to %d %s in this tank" % [cap, sp.name]
	var block: String = WalletSystem.purchase_block(world, cost(world))
	if not block.is_empty():
		return block
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var price: int = cost(world)
	var t: TankState = tank_state(world)
	LivestockSystem.of(world).stock(world, t.id, species, count)
	WalletSystem.spend(world, price, type_id())


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	var args: Dictionary = tank_args()
	args["species"] = String(species)
	args["count"] = count
	return args


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	read_tank_args(args)
	species = DataRead.as_string_name(args.get("species"))
	count = DataRead.as_int(args.get("count"))
