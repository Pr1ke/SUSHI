class_name CropTestSupport
extends RefCounted
## Test worlds for the crop system (M1-03): [GridTestSupport]'s 16 x 16 map
## with every land plot owned, so tiles x 8-15 (all land) are free to farm.

## Id of the test map.
const MAP: StringName = GridTestSupport.MAP


## A default world on the small map with all four land plots owned.
static func world(world_seed: int = 7) -> SimWorld:
	var w: SimWorld = GridTestSupport.small_world(null, world_seed)
	var grid: WorldGrid = w.map(MAP)
	for plot: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		grid.set_plot_owned(plot, true)
	return w


## Applies [param command] through a real tick; "" when applied, else the reason.
static func run(w: SimWorld, command: SimCommand) -> String:
	return GridTestSupport.run(w, command)


## Paints [param def] over [param rect] and returns the plot (after one tick).
static func paint(w: SimWorld, def: StringName, rect: Rect2i) -> CropPlot:
	var reason: String = run(w, PaintAreaCommand.new(MAP, def, rect))
	assert(reason.is_empty(), reason)
	return CropSystem.of(w).plot_at(w, MAP, rect.position)


## Runs the world for [param minutes] game minutes, tick by tick.
static func advance(w: SimWorld, minutes: float) -> void:
	for i: int in GameClock.ticks_from_minutes(minutes):
		w.step()


## Runs the world for [param minutes] with coarse fast-forward steps of 30
## minutes (the remainder tick by tick).
static func fast_forward(w: SimWorld, minutes: float) -> void:
	var steps: int = floori(minutes / 30.0)
	for i: int in steps:
		w.fast_forward_step(30.0)
	advance(w, minutes - steps * 30.0)


## Number of tiles of [param plot] at [param stage].
static func count(plot: CropPlot, stage: int) -> int:
	return plot.count_stage(stage)
