class_name FloodPaddyCommand
extends SimCommand
## Floods a paddy by hand: every tile's water level goes to 100, then falls
## over [member BalanceDef.paddy_flood_hours]. Rice grows only while flooded.
## Placeholder until M2-03 sluices; M1-06 turns it into an Owner job.
## [codeblock]
## SimDriver.push_command(FloodPaddyCommand.new(&"farm", paddy_id))
## [/codeblock]

## Map id.
var map_id: StringName = &""
## Entity id of the painted plot.
var plot_id: int = EntityStore.NONE


## Floods plot [param p_plot] of map [param p_map].
func _init(p_map: StringName = &"", p_plot: int = EntityStore.NONE) -> void:
	map_id = p_map
	plot_id = p_plot


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"flood_paddy"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = CropSites.check_plot(world, map_id, plot_id)
	if not reason.is_empty():
		return reason
	if CropSites.plot_type_of(world, map_id, plot_id) != CropPlot.PADDY:
		return "Only paddies can be flooded"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	CropSystem.of(world).fill_water(world, map_id, plot_id)


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "plot": plot_id}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	plot_id = DataRead.as_int(args.get("plot"))
