class_name ClearCropCommand
extends SimCommand
## Uproots the crops on a plot (or part of it), for example a shiso bed that
## would otherwise regrow forever. Nothing is harvested and seeds aren't
## refunded; water and fertility stay.
## [codeblock]
## SimDriver.push_command(ClearCropCommand.new(&"farm", field_id))
## [/codeblock]

## Map id.
var map_id: StringName = &""
## Entity id of the painted plot.
var plot_id: int = EntityStore.NONE
## Tiles to clear, in map coordinates; empty means the whole plot.
var area: Rect2i = Rect2i()


## Clears plot [param p_plot] of map [param p_map] (all of it, or only [param p_area]).
func _init(p_map: StringName = &"", p_plot: int = EntityStore.NONE, p_area: Rect2i = Rect2i()) -> void:
	map_id = p_map
	plot_id = p_plot
	area = p_area


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"clear_crop"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = CropSites.check_plot(world, map_id, plot_id)
	if not reason.is_empty():
		return reason
	var counts: Dictionary = CropSystem.of(world).count_tiles(world, map_id, plot_id, area)
	if DataRead.as_int(counts.get("planted")) <= 0:
		return "Nothing is planted here"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	CropSystem.of(world).clear(world, map_id, plot_id, area)


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	var out: Dictionary = {"map": String(map_id), "plot": plot_id}
	if area.size.x > 0 and area.size.y > 0:
		out["area"] = CropCommandArgs.write_area(area)
	return out


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	plot_id = DataRead.as_int(args.get("plot"))
	area = CropCommandArgs.read_area(args.get("area"))
