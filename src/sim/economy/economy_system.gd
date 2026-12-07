class_name EconomySystem
extends SimSystem
## Recurring costs (GDD §12, D6): running costs every game hour, wages and
## interest every game day. Slot [constant TickOrder.ECONOMY]. Everything is filed
## in the [Ledger] through [WalletSystem.add], which never refuses: wages and
## running costs keep being paid below the credit limit.
##
## - **Running costs:** every hour, the sum of
##   [member PlaceableDef.running_cost_per_hour] of every placed structure on
##   every map (category [code]running_costs[/code]).
## - **Wages:** every midnight, the sum over every system that offers
##   [code]daily_wages(world: SimWorld) -> int[/code] (category [code]wages[/code]).
##   M1-06's StaffSystem implements it with [method BalanceDef.wage_for]; with no
##   staff nothing is charged.
## - **Interest:** every midnight, [member BalanceDef.credit_interest_per_day] of
##   the debt (coins below zero), rounded up (category [code]interest[/code]).
##
## Charges made at midnight (and at the 00:00 hour) belong to the day that just
## ended. Reads the clock's [code]hour_started[/code] and [code]day_started[/code]
## events, so live ticks and fast-forward steps charge the same.

## System id.
const ID: StringName = &"economy"
## Name of the method a staff system offers: total wages due for one day.
const WAGE_METHOD: StringName = &"daily_wages"


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.ECONOMY


## Charges the hour's running costs and the day's wages when the clock crossed them.
func tick(world: SimWorld, _dt_min: float) -> void:
	_settle(world)


## The same as live ticks: every boundary crossed in the step is charged.
func fast_forward(world: SimWorld, _dt_min: float) -> void:
	_settle(world)


## Coins per game hour all placed structures cost to run now.
static func hourly_running_costs(world: SimWorld) -> int:
	var total: int = 0
	for map_id: StringName in world.map_ids():
		for s: PlacedStructure in world.map(map_id).structures():
			var def: PlaceableDef = world.content.placeable(s.def_id)
			if def != null:
				total += def.running_cost_per_hour
	return total


## Coins of wages due per game day now (0 without staff).
static func total_daily_wages(world: SimWorld) -> int:
	var total: int = 0
	for s: SimSystem in world.systems:
		if s.has_method(WAGE_METHOD):
			total += DataRead.as_int(s.call(WAGE_METHOD, world))
	return total


func _settle(world: SimWorld) -> void:
	for e: SimEvent in world.events.items():
		if e.type == ClockSystem.EVENT_HOUR:
			var hour: int = DataRead.as_int(e.data.get("hour"))
			var day: int = DataRead.as_int(e.data.get("day"))
			WalletSystem.add(world, -hourly_running_costs(world), &"running_costs", day - 1 if hour == 0 else day)
		elif e.type == ClockSystem.EVENT_DAY:
			var ended: int = DataRead.as_int(e.data.get("day")) - 1
			WalletSystem.add(world, -total_daily_wages(world), &"wages", ended)
			var debt: int = maxi(-WalletSystem.balance(world), 0)
			var interest: int = ceili(debt * world.content.balance().credit_interest_per_day)
			WalletSystem.add(world, -interest, &"interest", ended)
