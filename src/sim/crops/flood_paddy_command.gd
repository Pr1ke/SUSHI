class_name FloodPaddyCommand
extends SimCommand
## Floods a paddy by hand: every tile's water level goes to 100, then falls
## over [member BalanceDef.paddy_flood_hours]. Rice grows only while flooded.
## Placeholder until M2-03 sluices; M1-06 turns it into an Owner job.
## [codeblock]
## SimDriver.push_command(FloodPaddyCommand.new(&"farm", Vector2i(70, 100)))
## [/codeblock]

## Map id.
var map_id: StringName = &""
## Any tile of the plot (the UI passes the clicked tile; jobs the plot's
## [member CropPlot.rect] position). Plots are found by tile, not by entity id,
## so command logs and scenarios stay valid when other structures are added.
var cell: Vector2i = Vector2i.ZERO


## Floods the plot at [param p_cell] of map [param p_map].
func _init(p_map: StringName = &"", p_cell: Vector2i = Vector2i.ZERO) -> void:
	map_id = p_map
	cell = p_cell


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"flood_paddy"


## Entity id of the plot at [member cell], or [constant EntityStore.NONE].
func plot_id(world: SimWorld) -> int:
	return CropSites.plot_id_at(world, map_id, cell)


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = CropSites.check_plot(world, map_id, plot_id(world))
	if not reason.is_empty():
		return reason
	if CropSites.plot_type_of(world, map_id, plot_id(world)) != CropPlot.PADDY:
		return "Only paddies can be flooded"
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
