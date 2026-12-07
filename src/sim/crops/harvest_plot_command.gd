class_name HarvestPlotCommand
extends SimCommand
## Harvests every ready (mature or overripe) tile of a field or paddy. The
## items go into the plot's output ([member CropPlot.output]) until storage and
## porters pick them up (M1-05, M1-06).
## [codeblock]
## SimDriver.push_command(HarvestPlotCommand.new(&"farm", Vector2i(70, 100)))
## [/codeblock]

## Map id.
var map_id: StringName = &""
## Any tile of the plot (the UI passes the clicked tile; jobs the plot's
## [member CropPlot.rect] position). Plots are found by tile, not by entity id,
## so command logs and scenarios stay valid when other structures are added.
var cell: Vector2i = Vector2i.ZERO


## Harvests the plot at [param p_cell] of map [param p_map].
func _init(p_map: StringName = &"", p_cell: Vector2i = Vector2i.ZERO) -> void:
	map_id = p_map
	cell = p_cell


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"harvest_plot"


## Entity id of the plot at [member cell], or [constant EntityStore.NONE].
func plot_id(world: SimWorld) -> int:
	return CropSites.plot_id_at(world, map_id, cell)


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = CropSites.check_plot(world, map_id, plot_id(world))
	if not reason.is_empty():
		return reason
	var counts: Dictionary = CropSystem.of(world).count_tiles(world, map_id, plot_id(world))
	if DataRead.as_int(counts.get("ready")) <= 0:
		return "Nothing is ready to harvest"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	CropSystem.of(world).harvest(world, map_id, plot_id(world))


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "x": cell.x, "y": cell.y}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	cell = Vector2i(DataRead.as_int(args.get("x")), DataRead.as_int(args.get("y")))
