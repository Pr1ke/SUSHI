class_name LivestockTestSupport
extends RefCounted
## Livestock test worlds (M1-01) on [GridTestSupport]'s 16 x 16 map, with every
## plot owned and plenty of coins:
## - a sea intake at (1, 4) in the shallows;
## - tank A at (2, 3), 3 x 3 over x 2-4, y 3-5, touching the intake: connected;
## - tank B at (10, 10) ([method two_tank_world] only): no water source.

const MAP: StringName = GridTestSupport.MAP
## Origin of tank A (connected).
const TANK_A: Vector2i = Vector2i(2, 3)
## Origin of tank B (unconnected), only in [method two_tank_world].
const TANK_B: Vector2i = Vector2i(10, 10)
## Where the sea intake stands.
const INTAKE: Vector2i = Vector2i(1, 4)
## Coins the worlds start with.
const COINS: int = 100000
## Where [method stock_salmon] drops its feed pellets (a loose pile).
const FEED_PILE: Vector2i = Vector2i(9, 9)


## A world with the intake and tank A (connected), every plot owned, plenty of
## coins, after one tick (so the system has scanned the grid).
static func world_with_tank(world_seed: int = 7) -> SimWorld:
	var world: SimWorld = GridTestSupport.small_world(null, world_seed)
	var grid: WorldGrid = world.map(MAP)
	for x: int in 2:
		for y: int in 2:
			grid.set_plot_owned(Vector2i(x, y), true)
	WalletSystem.of(world).coins = COINS
	place(world, &"sea_intake", INTAKE)
	place(world, &"round_tank", TANK_A)
	return world


## [method world_with_tank] plus tank B at [constant TANK_B], with no water source.
static func two_tank_world(world_seed: int = 7) -> SimWorld:
	var world: SimWorld = world_with_tank(world_seed)
	place(world, &"round_tank", TANK_B)
	return world


## Places [param def] at [param at] through a real tick; fails loudly if rejected.
static func place(world: SimWorld, def: StringName, at: Vector2i) -> int:
	var cmd: PlaceStructureCommand = PlaceStructureCommand.new(MAP, def, at)
	var reason: String = GridTestSupport.run(world, cmd)
	assert(reason.is_empty(), "LivestockTestSupport.place %s at %s: %s" % [def, at, reason])
	return cmd.placed_id


## The structure id of the tank whose footprint covers [param tile].
static func tank_id_at(world: SimWorld, tile: Vector2i) -> int:
	return world.map(MAP).occupant(WorldGrid.Layer.BUILDING, tile.x, tile.y)


## Stocks [param count] salmon into the tank at [param tile] and fills its hopper
## (two commands through real ticks). Returns the tank state.
static func stock_salmon(world: SimWorld, tile: Vector2i, count: int = 20) -> TankState:
	var id: int = tank_id_at(world, tile)
	assert(GridTestSupport.run(world, StockFryCommand.new(MAP, id, &"salmon", count)).is_empty())
	StorageSystem.of(world).drop_loose(world, MAP, FEED_PILE, [ItemStack.of(&"feed_pellet", 40)] as Array[ItemStack])
	assert(GridTestSupport.run(world, FeedTankCommand.new(MAP, id)).is_empty())
	return LivestockSystem.of(world).tank(id)


## Runs [param minutes] game minutes tick by tick. [param each_tick] (optional,
## takes no arguments) runs before every tick, for pinning state.
static func run_minutes(world: SimWorld, minutes: float, each_tick: Callable = Callable()) -> void:
	var n: int = GameClock.ticks_from_minutes(minutes)
	for i: int in n:
		if each_tick.is_valid():
			each_tick.call()
		world.step()
