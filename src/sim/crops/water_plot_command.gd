class_name WaterPlotCommand
extends SimCommand
## Waters a field by hand: every tile's moisture goes to 100, then dries
## out over [member BalanceDef.field_moisture_hours] (placeholder watering until
## M2-03 irrigation; M1-06 turns it into an Owner job). Paddies are flooded with
## [FloodPaddyCommand] instead, and a field a well pump keeps moist needs none.
## [codeblock]
## SimDriver.push_command(WaterPlotCommand.new(&"farm", Vector2i(68, 124)))
## [/codeblock]

## Map id.
var map_id: StringName = &""
## Any tile of the plot (the UI passes the clicked tile; jobs the plot's
## [member CropPlot.rect] position). Plots are found by tile, not by entity id,
## so command logs and scenarios stay valid when other structures are added.
var cell: Vector2i = Vector2i.ZERO


## Waters the plot at [param p_cell] of map [param p_map].
func _init(p_map: StringName = &"", p_cell: Vector2i = Vector2i.ZERO) -> void:
	map_id = p_map
	cell = p_cell


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"water_plot"


## Entity id of the plot at [member cell], or [constant EntityStore.NONE].
func plot_id(world: SimWorld) -> int:
	return CropSites.plot_id_at(world, map_id, cell)


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = CropSites.check_plot(world, map_id, plot_id(world))
	if not reason.is_empty():
		return reason
	var plot_type: StringName = CropSites.plot_type_of(world, map_id, plot_id(world))
	if plot_type == CropPlot.PADDY:
		return "Paddies are flooded, not watered"
	var rect: Rect2i = world.map(map_id).structure(plot_id(world)).rect()
	if CropSites.well_feeds(world, map_id, rect, plot_type):
		return "The well already keeps this field moist"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	CropSystem.of(world).fill_water(world, map_id, plot_id(world))


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "x": cell.x, "y": cell.y}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	cell = Vector2i(DataRead.as_int(args.get("x")), DataRead.as_int(args.get("y")))
