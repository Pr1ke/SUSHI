class_name WalletSystem
extends SimSystem
## PLACEHOLDER coins holder until M1-12's Ledger/EconomySystem (TECH §3.1
## [code]economy[/code]). It only keeps the player's coin balance, so placement
## commands can check and deduct their cost.
##
## Everything goes through the static helpers below, so M1-12 can replace this
## class by re-pointing those few functions (or by deleting it and updating the
## three call sites: [PlaceStructureCommand], [PaintAreaCommand],
## [BuyLandPlotCommand]).
## [codeblock]
## WalletSystem.balance(world)                     # 20000 in a new game
## WalletSystem.can_afford(world, 4000)
## WalletSystem.spend(world, 4000, &"place_structure")   # pushes coins_changed
## [/codeblock]
## A new game sets the balance from [code]balance.json[/code] starting_coins
## ([NewGame]). D10: coins never go negative here; the co-op loan comes with M1-12.

## Pushed when the balance changes. Data: [code]{"delta", "balance", "reason"}[/code].
const EVENT_COINS_CHANGED: StringName = &"coins_changed"
## System id (and save key).
const ID: StringName = &"wallet"

## The player's coins.
var coins: int = 0


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.ECONOMY


## Nothing to do per tick.
func tick(_world: SimWorld, _dt_min: float) -> void:
	pass


## Nothing to do per fast-forward step.
func fast_forward(_world: SimWorld, _dt_min: float) -> void:
	pass


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	return {"coins": coins}


## See [method SimSystem.load_state].
func load_state(data: Dictionary) -> void:
	coins = DataRead.as_int(data.get("coins"))


## The wallet of [param world], or null when it has none (bare test worlds).
static func of(world: SimWorld) -> WalletSystem:
	return world.system(ID) as WalletSystem


## The player's coins (0 without a wallet).
static func balance(world: SimWorld) -> int:
	var wallet: WalletSystem = of(world)
	return wallet.coins if wallet != null else 0


## True when [param amount] coins can be paid now. Free things (amount <= 0)
## are always affordable, even without a wallet.
static func can_afford(world: SimWorld, amount: int) -> bool:
	return amount <= 0 or balance(world) >= amount


## Takes [param amount] coins (validated first with [method can_afford]) and
## pushes [constant EVENT_COINS_CHANGED]. Does nothing for amount <= 0.
static func spend(world: SimWorld, amount: int, reason: StringName) -> void:
	if amount <= 0:
		return
	add(world, -amount, reason)


## Changes the balance by [param delta] coins and pushes [constant EVENT_COINS_CHANGED].
static func add(world: SimWorld, delta: int, reason: StringName) -> void:
	var wallet: WalletSystem = of(world)
	if wallet == null or delta == 0:
		return
	wallet.coins += delta
	world.events.push(EVENT_COINS_CHANGED, EntityStore.NONE,
			{"delta": delta, "balance": wallet.coins, "reason": String(reason)})
