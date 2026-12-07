class_name WaterChangeCommand
extends TankCommand
## Manual water change (GDD §6, the "Water" rung 1): replaces part of a tank's
## water with clean water ([method LivestockSystem.water_change]). Free.
## [codeblock]
## SimDriver.push_command(WaterChangeCommand.new(&"farm", tank_id))
## [/codeblock]
## Pushes [code]water_changed[/code].


## A command changing the water of tank [param p_tank] on [param p_map].
func _init(p_map: StringName = &"", p_tank: int = EntityStore.NONE) -> void:
	map_id = p_map
	tank_id = p_tank


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"water_change"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	return check_tank(world)


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var t: TankState = tank_state(world)
	LivestockSystem.of(world).water_change(world, t.id)


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return tank_args()


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	read_tank_args(args)
