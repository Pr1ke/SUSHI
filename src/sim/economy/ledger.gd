class_name Ledger
extends RefCounted
## The coins ledger (GDD §12): every change to the player's coins, with a
## category, kept as lifetime totals, a bounded list of recent entries, and a
## bounded daily profit-and-loss record.
## [codeblock]
## ledger.record(tick, day, &"wages", -180)
## ledger.day_total(day, &"wages")      # -180
## ledger.day_profit(day)               # operating profit of the day
## [/codeblock]
## All amounts are integer coins (negative = money out). Pure data: it round-trips
## through [method to_dict] and [method from_dict].

## Categories that are not part of the operating profit: buying and selling
## assets, and debug changes.
const CAPITAL: Array[StringName] = [&"building", &"land", &"refund", &"debug"]
## Reasons (command ids and system names) that are filed under another category.
const CATEGORY_OF_REASON: Dictionary[StringName, StringName] = {
	&"place_structure": &"building",
	&"paint_area": &"building",
	&"buy_land_plot": &"land",
	&"plant_crop": &"seeds",
	&"stock_fry": &"fry",
	&"buy_from_supplier": &"supplier",
	&"debug_set_coins": &"debug",
	&"remove_structure": &"refund",
}

## Lifetime coins per category.
var totals: Dictionary[StringName, int] = {}
## The most recent entries, oldest first: [code]{"tick", "day", "category", "amount"}[/code].
var entries: Array[Dictionary] = []
## Day number -> {category: coins}. Only the latest [member max_days] days.
var days: Dictionary[int, Dictionary] = {}
## How many days of profit and loss are kept.
var max_days: int = 30
## How many recent entries are kept.
var max_entries: int = 200


## The category a coin change with [param reason] is filed under.
static func category_of(reason: StringName) -> StringName:
	return CATEGORY_OF_REASON.get(reason, reason)


## Adds a change of [param amount] coins to category [param category] on game
## day [param day]. Zero amounts are ignored.
func record(tick: int, day: int, category: StringName, amount: int) -> void:
	if amount == 0:
		return
	totals[category] = totals.get(category, 0) + amount
	entries.append({"tick": tick, "day": day, "category": String(category), "amount": amount})
	while entries.size() > max_entries:
		entries.pop_front()
	var row: Dictionary = days.get(day, {})
	row[category] = DataRead.as_int(row.get(category)) + amount
	days[day] = row
	_prune_days()


## Coins of [param category] over the whole game.
func total(category: StringName) -> int:
	return totals.get(category, 0)


## The sum of every category over the whole game.
func grand_total() -> int:
	var n: int = 0
	for category: StringName in totals:
		n += totals[category]
	return n


## Coins of [param category] on [param day] (0 when the day is gone or empty).
func day_total(day: int, category: StringName) -> int:
	var row: Dictionary = days.get(day, {})
	return DataRead.as_int(row.get(category))


## Positive amounts on [param day], capital moves excluded.
func day_income(day: int) -> int:
	return _day_sum(day, true)


## Negative amounts on [param day] as a positive number, capital moves excluded.
func day_costs(day: int) -> int:
	return -_day_sum(day, false)


## Operating profit of [param day]: income minus costs, without buying or
## selling assets ([constant CAPITAL]).
func day_profit(day: int) -> int:
	return day_income(day) - day_costs(day)


## Net change of the balance on [param day], every category included.
func day_net(day: int) -> int:
	var n: int = 0
	for category: StringName in categories_of(day):
		n += day_total(day, category)
	return n


## The categories with entries on [param day], sorted.
func categories_of(day: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for category: Variant in days.get(day, {}):
		out.append(StringName(str(category)))
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## The days kept, ascending.
func kept_days() -> Array[int]:
	var out: Array[int] = []
	out.assign(days.keys())
	out.sort()
	return out


## The ledger as JSON-safe data.
func to_dict() -> Dictionary:
	var total_out: Dictionary = {}
	for category: StringName in _sorted(totals.keys()):
		total_out[String(category)] = totals[category]
	var day_out: Array = []
	for day: int in kept_days():
		var row: Dictionary = {}
		for category: StringName in categories_of(day):
			row[String(category)] = day_total(day, category)
		day_out.append({"day": day, "rows": row})
	return {"totals": total_out, "entries": entries.duplicate(true), "days": day_out}


## Restores [param data] from [method to_dict]. Limits come from [param balance].
static func from_dict(data: Dictionary, balance: BalanceDef = null) -> Ledger:
	var l: Ledger = Ledger.new()
	if balance != null:
		l.max_days = balance.ledger_days
		l.max_entries = balance.ledger_entries
	var total_in: Dictionary = DataRead.as_dict(data.get("totals"))
	for key: Variant in total_in:
		l.totals[StringName(str(key))] = DataRead.as_int(total_in[key])
	for e: Variant in DataRead.as_array(data.get("entries")):
		var d: Dictionary = DataRead.as_dict(e)
		l.entries.append({"tick": DataRead.as_int(d.get("tick")), "day": DataRead.as_int(d.get("day")),
				"category": DataRead.as_string(d.get("category")), "amount": DataRead.as_int(d.get("amount"))})
	for e: Variant in DataRead.as_array(data.get("days")):
		var d: Dictionary = DataRead.as_dict(e)
		var row: Dictionary = {}
		var rows_in: Dictionary = DataRead.as_dict(d.get("rows"))
		for key: Variant in rows_in:
			row[StringName(str(key))] = DataRead.as_int(rows_in[key])
		l.days[DataRead.as_int(d.get("day"))] = row
	return l


func _day_sum(day: int, positive: bool) -> int:
	var n: int = 0
	var row: Dictionary = days.get(day, {})
	for category: Variant in row:
		var key: StringName = StringName(str(category))
		if CAPITAL.has(key):
			continue
		var v: int = DataRead.as_int(row[category])
		if (v > 0) == positive:
			n += v
	return n


func _prune_days() -> void:
	while days.size() > max_days:
		days.erase(kept_days()[0])


static func _sorted(keys: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for k: Variant in keys:
		out.append(StringName(str(k)))
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out
