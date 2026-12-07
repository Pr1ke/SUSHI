class_name PlantCropCommand
extends SimCommand
## Plants a crop on the empty tiles of a field or paddy and pays the seeds
## ([member BalanceDef.seed_price_per_tile] per tile). Tiles that already grow
## something are skipped.
## [codeblock]
## SimDriver.push_command(PlantCropCommand.new(&"farm", Vector2i(70, 100), &"rice"))
## SimDriver.push_command(PlantCropCommand.new(&"farm", Vector2i(68, 124), &"cucumber", Rect2i(68, 124, 3, 6)))
## [/codeblock]

## Map id.
var map_id: StringName = &""
## Any tile of the plot (the UI passes the clicked tile; jobs the plot's
## [member CropPlot.rect] position). Plots are found by tile, not by entity id,
## so command logs and scenarios stay valid when other structures are added.
var cell: Vector2i = Vector2i.ZERO
## Crop id from [code]data/crops.json[/code].
var crop_id: StringName = &""
## Tiles to plant, in map coordinates; empty means the whole plot.
var area: Rect2i = Rect2i()


## Plants [param p_crop] on the plot at [param p_cell] of map [param p_map] (all of it,
## or only [param p_area]).
func _init(p_map: StringName = &"", p_cell: Vector2i = Vector2i.ZERO, p_crop: StringName = &"",
		p_area: Rect2i = Rect2i()) -> void:
	map_id = p_map
	cell = p_cell
	crop_id = p_crop
	area = p_area


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"plant_crop"


## Entity id of the plot at [member cell], or [constant EntityStore.NONE].
func plot_id(world: SimWorld) -> int:
	return CropSites.plot_id_at(world, map_id, cell)


## Tiles that would be planted now.
func tiles_to_plant(world: SimWorld) -> int:
	var crops: CropSystem = CropSystem.of(world)
	if crops == null:
		return 0
	return DataRead.as_int(crops.count_tiles(world, map_id, plot_id(world), area).get("empty"))


## The seed price for planting now.
func total_cost(world: SimWorld) -> int:
	return tiles_to_plant(world) * world.content.balance().seed_price_per_tile


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var reason: String = CropSites.check_plot(world, map_id, plot_id(world))
	if not reason.is_empty():
		return reason
	var def: CropDef = world.content.crop(crop_id)
	if def == null:
		return "Unknown crop \"%s\"" % crop_id
	if def.unlock != &"start":
		return "%s is not unlocked yet" % def.name   # research arrives in M3
	var plot_type: StringName = CropSites.plot_type_of(world, map_id, plot_id(world))
	if not def.plots.has(plot_type):
		var plot_def: PlaceableDef = world.content.placeable(world.map(map_id).structure(plot_id(world)).def_id)
		return "%s doesn't grow in a %s" % [def.name, plot_def.name.to_lower()]
	if tiles_to_plant(world) <= 0:
		return "No empty tiles to plant"
	return Placement.check_cost(world, total_cost(world))


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	CropSystem.of(world).plant(world, map_id, plot_id(world), crop_id, area)


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	var out: Dictionary = {"map": String(map_id), "x": cell.x, "y": cell.y, "crop": String(crop_id)}
	if area.size.x > 0 and area.size.y > 0:
		out["area"] = CropCommandArgs.write_area(area)
	return out


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	cell = Vector2i(DataRead.as_int(args.get("x")), DataRead.as_int(args.get("y")))
	crop_id = DataRead.as_string_name(args.get("crop"))
	area = CropCommandArgs.read_area(args.get("area"))
