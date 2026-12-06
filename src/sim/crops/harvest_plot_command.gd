class_name HarvestPlotCommand
extends SimCommand
## Harvests every ready (mature or overripe) tile of a field or paddy. The
## items go into the plot's output ([member CropPlot.output]) until storage and
## porters pick them up (M1-05, M1-06).
## [codeblock]
## SimDriver.push_command(HarvestPlotCommand.new(&"farm", paddy_id))
## [/codeblock]

## Map id.
var map_id: StringName = &""
## Entity id of the painted plot.
var plot_id: int = EntityStore.NONE


## Harvests plot [param p_plot] of map [param p_map].
func _init(p_map: StringName = &"", p_plot: int = EntityStore.NONE) -> void:
	map_id = p_map
	plot_id = p_plot


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"harvest_plot"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = CropSites.check_plot(world, map_id, plot_id)
	if not reason.is_empty():
		return reason
	var counts: Dictionary = CropSystem.of(world).count_tiles(world, map_id, plot_id)
	if DataRead.as_int(counts.get("ready")) <= 0:
		return "Nothing is ready to harvest"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	CropSystem.of(world).harvest(world, map_id, plot_id)


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "plot": plot_id}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	plot_id = DataRead.as_int(args.get("plot"))
