class_name WaterPlotCommand
extends SimCommand
## Waters a field by hand: every tile's moisture goes to 100, then dries
## out over [member BalanceDef.field_moisture_hours] (placeholder watering until
## M2-03 irrigation; M1-06 turns it into an Owner job). Paddies are flooded with
## [FloodPaddyCommand] instead, and a field a well pump keeps moist needs none.
## [codeblock]
## SimDriver.push_command(WaterPlotCommand.new(&"farm", field_id))
## [/codeblock]

## Map id.
var map_id: StringName = &""
## Entity id of the painted plot.
var plot_id: int = EntityStore.NONE


## Waters plot [param p_plot] of map [param p_map].
func _init(p_map: StringName = &"", p_plot: int = EntityStore.NONE) -> void:
	map_id = p_map
	plot_id = p_plot


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"water_plot"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = CropSites.check_plot(world, map_id, plot_id)
	if not reason.is_empty():
		return reason
	var plot_type: StringName = CropSites.plot_type_of(world, map_id, plot_id)
	if plot_type == CropPlot.PADDY:
		return "Paddies are flooded, not watered"
	var rect: Rect2i = world.map(map_id).structure(plot_id).rect()
	if CropSites.well_feeds(world, map_id, rect, plot_type):
		return "The well already keeps this field moist"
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
