class_name WalletSystem
extends SimSystem
## The player's coins and the [Ledger] (GDD §12, TECH §3.1 [code]economy[/code]).
## Wages, running costs and interest are charged by [EconomySystem]; this system
## only holds the balance and offers the static helpers every command uses.
## [codeblock]
## WalletSystem.balance(world)                          # 20000 in a new game
## WalletSystem.purchase_block(world, 4000)             # "" or why it is blocked
## WalletSystem.spend(world, 4000, &"place_structure")  # filed under "building"
## WalletSystem.add(world, -180, &"wages", day)         # never blocked
## [/codeblock]
## **Credit (D10, GDD §12).** Coins may go below zero down to
## [member BalanceDef.credit_limit]. [method can_afford] and [method purchase_block]
## answer for purchases the player starts (buildings, supplier orders, feed); they
## are blocked at the limit. [method add] itself never refuses, so wages and
## running costs keep being paid and the game never stops.
## A new game sets the balance from [code]balance.json[/code] starting_coins ([NewGame]).

## Pushed when the balance changes. Data: [code]{"delta", "balance", "reason", "category"}[/code].
const EVENT_COINS_CHANGED: StringName = &"coins_changed"
## System id (and save key).
const ID: StringName = &"wallet"

## The player's coins. May be negative down to the credit limit (and below it
## through wages and running costs).
var coins: int = 0
## Every coin change, by category.
var ledger: Ledger = Ledger.new()


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.ECONOMY - 50


## Nothing to do per tick.
func tick(_world: SimWorld, _dt_min: float) -> void:
	pass


## Nothing to do per fast-forward step.
func fast_forward(_world: SimWorld, _dt_min: float) -> void:
	pass


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	return {"coins": coins, "ledger": ledger.to_dict()}


## See [method SimSystem.load_state]. A save without a ledger starts a fresh one.
func load_state(data: Dictionary) -> void:
	coins = DataRead.as_int(data.get("coins"))
	ledger = Ledger.from_dict(DataRead.as_dict(data.get("ledger")))


## The wallet of [param world], or null when it has none (bare test worlds).
static func of(world: SimWorld) -> WalletSystem:
	return world.system(ID) as WalletSystem


## The player's coins (0 without a wallet).
static func balance(world: SimWorld) -> int:
	var wallet: WalletSystem = of(world)
	return wallet.coins if wallet != null else 0


## The Co-op credit limit in coins.
static func credit_limit(world: SimWorld) -> int:
	return world.content.balance().credit_limit


## Coins that can still be spent on purchases: the balance plus the unused credit.
static func available(world: SimWorld) -> int:
	return balance(world) + credit_limit(world)


## True when [param amount] coins can be paid now, with credit. Free things
## (amount <= 0) are always affordable, even without a wallet.
static func can_afford(world: SimWorld, amount: int) -> bool:
	return amount <= 0 or available(world) >= amount


## "" when the player may buy something for [param amount], else the reason, for
## the player: not enough coins, or the credit limit reached.
static func purchase_block(world: SimWorld, amount: int) -> String:
	if can_afford(world, amount):
		return ""
	if balance(world) >= 0:
		return "Not enough coins (needs %d, you have %d, the Co-op lends up to %d more)" % [
				amount, balance(world), credit_limit(world)]
	return "The Co-op's credit limit stops this purchase (needs %d, you can borrow %d more)" % [
			amount, maxi(available(world), 0)]


## Takes [param amount] coins (validated first with [method can_afford]) and files
## it under the category of [param reason]. Does nothing for amount <= 0.
static func spend(world: SimWorld, amount: int, reason: StringName) -> void:
	if amount <= 0:
		return
	add(world, -amount, reason)


## Changes the balance by [param delta] coins, files it in the ledger under the
## category of [param reason] ([method Ledger.category_of]) and pushes
## [constant EVENT_COINS_CHANGED]. Never refuses. [param day] is the game day the
## change belongs to (-1 = today), for charges made at midnight.
static func add(world: SimWorld, delta: int, reason: StringName, day: int = -1) -> void:
	var wallet: WalletSystem = of(world)
	if wallet == null or delta == 0:
		return
	var category: StringName = Ledger.category_of(reason)
	var b: BalanceDef = world.content.balance()
	wallet.ledger.max_days = b.ledger_days
	wallet.ledger.max_entries = b.ledger_entries
	wallet.coins += delta
	wallet.ledger.record(world.clock.ticks, world.clock.day() if day < 0 else day, category, delta)
	world.events.push(EVENT_COINS_CHANGED, EntityStore.NONE,
			{"delta": delta, "balance": wallet.coins, "reason": String(reason), "category": String(category)})
