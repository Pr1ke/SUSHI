class_name ClearCropCommand
extends SimCommand
## Uproots the crops on a plot (or part of it), for example a shiso bed that
## would otherwise regrow forever. Nothing is harvested and seeds aren't
## refunded; water and fertility stay.
## [codeblock]
## SimDriver.push_command(ClearCropCommand.new(&"farm", Vector2i(68, 124)))
## [/codeblock]

## Map id.
var map_id: StringName = &""
## Any tile of the plot (the UI passes the clicked tile; jobs the plot's
## [member CropPlot.rect] position). Plots are found by tile, not by entity id,
## so command logs and scenarios stay valid when other structures are added.
var cell: Vector2i = Vector2i.ZERO
## Tiles to clear, in map coordinates; empty means the whole plot.
var area: Rect2i = Rect2i()


## Clears the plot at [param p_cell] of map [param p_map] (all of it, or only [param p_area]).
func _init(p_map: StringName = &"", p_cell: Vector2i = Vector2i.ZERO, p_area: Rect2i = Rect2i()) -> void:
	map_id = p_map
	cell = p_cell
	area = p_area


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"clear_crop"


## Entity id of the plot at [member cell], or [constant EntityStore.NONE].
func plot_id(world: SimWorld) -> int:
	return CropSites.plot_id_at(world, map_id, cell)


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = CropSites.check_plot(world, map_id, plot_id(world))
	if not reason.is_empty():
		return reason
	var counts: Dictionary = CropSystem.of(world).count_tiles(world, map_id, plot_id(world), area)
	if DataRead.as_int(counts.get("planted")) <= 0:
		return "Nothing is planted here"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	CropSystem.of(world).clear(world, map_id, plot_id(world), area)


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	var out: Dictionary = {"map": String(map_id), "x": cell.x, "y": cell.y}
	if area.size.x > 0 and area.size.y > 0:
		out["area"] = CropCommandArgs.write_area(area)
	return out


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	cell = Vector2i(DataRead.as_int(args.get("x")), DataRead.as_int(args.get("y")))
	area = CropCommandArgs.read_area(args.get("area"))
