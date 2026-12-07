class_name HarvestTankCommand
extends TankCommand
## Harvests a tank into its output buffer (GDD §8.2): every fish, or only the fish
## weighing at least [member min_kg] (partial harvest by size).
## [codeblock]
## SimDriver.push_command(HarvestTankCommand.new(&"farm", tank_id))         # full
## SimDriver.push_command(HarvestTankCommand.new(&"farm", tank_id, 4.0))    # >= 4 kg only
## [/codeblock]
## See [method LivestockSystem.harvest] for the items made. Pushes [code]harvested[/code].

## Size threshold in kg; 0 (or less) harvests every fish.
var min_kg: float = 0.0


## A command harvesting tank [param p_tank] on [param p_map].
func _init(p_map: StringName = &"", p_tank: int = EntityStore.NONE, p_min_kg: float = 0.0) -> void:
	map_id = p_map
	tank_id = p_tank
	min_kg = p_min_kg


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"harvest_tank"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = check_tank(world)
	if not reason.is_empty():
		return reason
	var t: TankState = tank_view(world)
	if not t.is_stocked():
		return "The tank is empty"
	var sp: SpeciesDef = world.content.species(t.cohort.species)
	if sp == null:
		return "Unknown species \"%s\"" % t.cohort.species
	if min_kg > 0.0 and t.cohort.count_at_or_above(sp, min_kg) == 0:
		return "No fish weigh %s kg or more yet" % ContentText.format_number(min_kg)
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var t: TankState = tank_state(world)
	LivestockSystem.of(world).harvest(world, t.id, min_kg)


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	var args: Dictionary = tank_args()
	args["min_kg"] = min_kg
	return args


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	read_tank_args(args)
	min_kg = DataRead.as_float(args.get("min_kg"))
