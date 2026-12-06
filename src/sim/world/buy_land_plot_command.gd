class_name BuyLandPlotCommand
extends SimCommand
## Buys one land plot (32 × 32 on the farm) next to land the player already owns
## (GDD §13), for [member BalanceDef.land_plot_price] coins.
## [codeblock]
## SimDriver.push_command(BuyLandPlotCommand.new(&"farm", Vector2i(3, 3)))
## [/codeblock]
## Pushes [code]land_plot_bought[/code] (data [code]map, plot[/code]) and
## [code]coins_changed[/code]. Interior maps have no plots: they grow by
## expansion purchases instead (M1-09).

## Map id.
var map_id: StringName = &""
## Plot coordinate (tile / plot size).
var plot: Vector2i = Vector2i.ZERO


## A command buying [param p_plot] on map [param p_map].
func _init(p_map: StringName = &"", p_plot: Vector2i = Vector2i.ZERO) -> void:
	map_id = p_map
	plot = p_plot


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"buy_land_plot"


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	var grid: WorldGrid = world.map(map_id)
	if grid == null:
		return "Unknown map \"%s\"" % map_id
	if not grid.has_plots():
		return "This map has no land plots"
	if not grid.has_plot(plot):
		return "Outside the map"
	if grid.is_plot_owned(plot):
		return "You already own this land"
	if not grid.borders_owned_plot(plot):
		return "Only land next to yours is for sale"
	return Placement.check_cost(world, world.content.balance().land_plot_price)


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	world.map(map_id).set_plot_owned(plot, true)
	world.events.push(&"land_plot_bought", EntityStore.NONE, {"map": String(map_id), "plot": plot})
	WalletSystem.spend(world, world.content.balance().land_plot_price, type_id())


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "x": plot.x, "y": plot.y}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	plot = Vector2i(DataRead.as_int(args.get("x")), DataRead.as_int(args.get("y")))
