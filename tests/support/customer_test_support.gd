class_name CustomerTestSupport
extends RefCounted
## Test helpers for the customer flow (M1-10): a shack world, a clock helper and
## a group spawner, so the flow tests do not repeat the setup.

## The interior map of every world here.
const SHACK: StringName = NewGame.SHACK


## A new-game world (farm + shack), one tick done so the restaurant exists.
static func world(world_seed: int = 5) -> SimWorld:
	var w: SimWorld = NewGame.create_world(world_seed)
	w.step()                                   # creates the restaurant records
	return w


## Stocks the shack's import hatch with every ingredient of the M1 menu (40
## units each), so no dish is sold out (M1-11) in tests that run guests without
## the stub pass. The next scan clears [member RestaurantState.sold_out].
static func stock_shack(w: SimWorld) -> void:
	var hatch: HatchState = DockSystem.of(w).hatch_on(SHACK)
	for item: StringName in [&"salmon_portion", &"shari", &"cucumber", &"nori_sheet"]:
		hatch.stock.add(ItemStack.of(item, 40))
	restaurant(w).sold_out = [] as Array[StringName]


## The shack restaurant of [param w].
static func restaurant(w: SimWorld) -> RestaurantState:
	return RestaurantSystem.of(w).restaurant(SHACK)


## Runs the world for [param minutes] game minutes, tick by tick (like
## [CropTestSupport.advance]).
static func advance(w: SimWorld, minutes: float) -> void:
	for i: int in GameClock.ticks_from_minutes(minutes):
		w.step()


## Steps until the clock reads [param hour]:[param minute] today (forward only).
static func run_to(w: SimWorld, hour: int, minute: int) -> void:
	w.clock.skip_to_time_of_day(hour, minute)
	w.step()


## Steps until [param check] returns true, or [param max_minutes] game minutes
## passed (returns false then). Checks happen once per tick, like the flow.
static func advance_until(w: SimWorld, check: Callable, max_minutes: float = 60.0) -> bool:
	var limit: int = GameClock.ticks_from_minutes(max_minutes)
	for i: int in limit:
		if check.call():
			return true
		w.step()
	return check.call()


## Stops the natural arrivals of the shack ([member RestaurantState.arrival_scale]
## = 0), so a test sees only the groups it spawned. The flow states still run.
static func stop_arrivals(w: SimWorld) -> void:
	restaurant(w).arrival_scale = 0.0


## Spawns one group of [param segment] with [param size] members straight into
## the queue (the arrival generator's spawn, without the draw).
static func spawn(w: SimWorld, segment: StringName, size: int) -> CustomerGroup:
	var r: RestaurantState = restaurant(w)
	return CustomerFlow.spawn(w, RestaurantSystem.of(w), r, segment, size)


## Coins the wallet holds right now.
static func coins(w: SimWorld) -> int:
	return WalletSystem.of(w).coins
