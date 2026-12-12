class_name BalanceDef
extends RefCounted
## Global tuning constants (CONTENT §1, §3, §6, §8, §11). File:
## [code]data/balance.json[/code], an array of sections:
## [codeblock]
## [{"id": "economy", "starting_coins": 20000, "seed_price_per_tile": 5},
##  {"id": "freshness", "freshness_hours_ambient": 24, ...}, ...]
## [/codeblock]
## Sections only group the file; every constant is a field here with the same
## name as in the JSON: [code]world.content.balance().starting_coins[/code].
##
## Adding a constant: add the field below, read it in the section's branch of
## [method read_section], put it in the JSON, and note its CONTENT source.
## Structural constants of the tick model (ticks per hour, days per week) stay in
## [GameClock]: they are not tuning numbers.

## Section ids, in file order. Every one must be present exactly once.
const SECTIONS: Array[StringName] = [&"economy", &"restaurant", &"customers", &"freshness", &"quality", &"crops",
		&"livestock", &"storage", &"wages", &"staff", &"kitchen"]
## Quality grades from worst to best (CONTENT §6).
const GRADES: Array[StringName] = [&"C", &"B", &"A", &"S"]
## Staff roles that draw a wage (M1-06 may add roles here and in the data).
const WAGE_ROLES: Array[StringName] = [&"fish_handler", &"farmer", &"porter", &"cook", &"server", &"dishwasher"]

# economy
## Coins at the start of a new game.
var starting_coins: int = 0
## Supplier price of seeds, per tile planted.
var seed_price_per_tile: int = 0
## Price of one land plot (32 x 32 tiles) next to land the player owns. Placeholder:
## CONTENT has no land price yet (M0-05 picked 5,000; M1-12 tunes it).
var land_plot_price: int = 0
## Coins the Fishermen's Co-op lets the player go below zero (GDD §12). At the
## limit purchases are blocked; wages and running costs never are. Baseline: fixed
## (the credit line growing with assets comes later).
var credit_limit: int = 0
## Daily interest on debt (coins below zero), as a fraction. Charged at midnight.
var credit_interest_per_day: float = 0.0
## Fraction of the price refunded when the player removes a building (D10).
var refund_fraction: float = 0.0
## Game minutes from a supplier order to its delivery (CONTENT §11).
var supplier_lead_minutes: int = 0
## Most units of one item a single supplier order may hold.
var supplier_max_units: int = 0
## Id of the import hatch building. M1-17 adds it; until then orders for the
## restaurant fall back to farm storage.
var import_hatch_def: StringName = &""
## Id of the supply crate by the farm gate, where farm deliveries unload first.
var supply_crate_def: StringName = &""
## Days of daily profit and loss the ledger keeps.
var ledger_days: int = 0
## Latest individual ledger entries the ledger keeps (totals are kept forever).
var ledger_entries: int = 0

# restaurant
## Default opening hours of a restaurant.
var opening_hours: Array[TimeWindow] = []
## Customer groups per game hour arriving at the starter shack, before the
## time-of-day, reputation and other factors (TECH §4.5).
var arrival_groups_per_hour: float = 0.0

# customers
## Customer flow tuning (M1-10, CONTENT §8): arrivals, seats, satisfaction, reviews.
var customers: CustomerTuning = CustomerTuning.new()

# freshness
## Game hours for raw seafood to go from 100 to 0 freshness at ambient temperature.
var freshness_hours_ambient: float = 0.0
## The same in cold storage. (A freezer stops decay.)
var freshness_hours_cold: float = 0.0
## Produce decays at this fraction of the seafood rate.
var produce_decay_factor: float = 0.0
## At or above this freshness there is no grade penalty; below it, -1 grade.
var freshness_full_grade_min: float = 0.0
## Below this freshness an item can't be served raw.
var freshness_raw_min: float = 0.0

# quality
## Price and satisfaction multiplier per grade (keys: [constant GRADES]).
var grade_multipliers: Dictionary[StringName, float] = {}

# crops
## Fertility restored per unit of fertilizer per tile.
var fertility_per_fertilizer: float = 0.0
## Fertility restored per game day by nutrient-rich irrigation.
var fertility_irrigation_per_day: float = 0.0
## Below this fertility, yield drops to [member fertility_low_yield].
var fertility_low_threshold: float = 0.0
## Yield multiplier below [member fertility_low_threshold].
var fertility_low_yield: float = 0.0
## Fertility of ground that has never been farmed (a newly painted plot).
var plot_start_fertility: float = 0.0
## Game hours a watered field tile stays moist (moisture falls from 100 to 0).
## Placeholder watering until M2-03 irrigation.
var field_moisture_hours: float = 0.0
## Game hours a flooded paddy holds water (water level falls from 100 to 0).
var paddy_flood_hours: float = 0.0
## A field whose tiles come within this many tiles of a well pump is kept moist
## by it (placeholder until M2-03).
var well_reach_tiles: int = 0
## Growth fraction (0..1) at which a seed becomes a sprout.
var stage_sprout_at: float = 0.0
## Growth fraction at which a sprout becomes a growing plant.
var stage_growing_at: float = 0.0
## Growth fraction a regrowing plant drops back to after a harvest.
var regrow_start_progress: float = 0.0
## Game hours a crop stays mature before it turns overripe.
var overripe_after_hours: float = 0.0
## Game hours of overripeness for a crop's quality to fall from 100 to 0.
var overripe_quality_hours: float = 0.0
## Harvests from a tile whose quality is below this drop one grade.
var overripe_full_grade_min: float = 0.0

# livestock
## °C outside the ideal range at which the temperature condition has fallen to
## [member temp_tolerance_condition] (it falls linearly from 1.0, and is 0 beyond).
var temp_tolerance: float = 0.0
## Temperature condition at [member temp_tolerance] °C outside the ideal range.
var temp_tolerance_condition: float = 0.0
## The rest of the livestock model's numbers (M1-01), read from the same section.
var livestock: LivestockTuning = LivestockTuning.new()

# storage
## Units of one item that fit in one crate. Storage capacity is counted in
## crates, each holding one item type (D15); porters and drones carry one crate.
var crate_units: int = 0
## The item spoiled food turns into when its freshness reaches 0 (compost).
var spoiled_item: StringName = &""

# wages
## Coins per game day for a skill-1 staff member, by role (CONTENT §1). The Owner
## draws no wage.
var wage_per_day: Dictionary[StringName, int] = {}
## Wage growth per skill level above 1 (GDD §11: wages scale with skill).
var wage_skill_step: float = 0.0

# staff
## Staff, jobs and pathing tuning (M1-06, CONTENT §1).
var staff: StaffTuning = StaffTuning.new()

# kitchen
## Kitchen line tuning (M1-11, CONTENT §5 "Kitchen numbers"): the pass, the
## stations, washing and the waste bin.
var kitchen: KitchenTuning = KitchenTuning.new()


## The multiplier of [param grade] (1.0 for an unknown grade).
func grade_multiplier(grade: StringName) -> float:
	return grade_multipliers.get(grade, 1.0)


## True when [param minute_of_day] falls inside the default opening hours.
func is_open_at(minute_of_day: int) -> bool:
	for window: TimeWindow in opening_hours:
		if window.contains(minute_of_day):
			return true
	return false


## Reads the section entry [param r] into this object. Unknown section ids are
## reported; the caller reports missing sections.
func read_section(r: ContentEntryReader) -> void:
	match r.id:
		&"economy":
			starting_coins = r.req_int("starting_coins", 0)
			seed_price_per_tile = r.req_int("seed_price_per_tile", 0)
			land_plot_price = r.req_int("land_plot_price", 0)
			credit_limit = r.req_int("credit_limit", 0)
			credit_interest_per_day = r.req_float("credit_interest_per_day", 0.0, 1.0)
			refund_fraction = r.req_float("refund_fraction", 0.0, 1.0)
			supplier_lead_minutes = r.req_int("supplier_lead_minutes", 0, 1440)
			supplier_max_units = r.req_int("supplier_max_units", 1, 10000)
			import_hatch_def = r.req_key("import_hatch_def")
			supply_crate_def = r.req_key("supply_crate_def")
			ledger_days = r.req_int("ledger_days", 1, 365)
			ledger_entries = r.req_int("ledger_entries", 1, 10000)
		&"restaurant":
			opening_hours = TimeWindow.read_list(r, "opening_hours", true)
			arrival_groups_per_hour = r.req_float("arrival_groups_per_hour", 0.0, 1000.0)
		&"customers":
			customers = CustomerTuning.read(r)
		&"freshness":
			freshness_hours_ambient = r.req_float("freshness_hours_ambient", 0.0, INF, true)
			freshness_hours_cold = r.req_float("freshness_hours_cold", 0.0, INF, true)
			produce_decay_factor = r.req_float("produce_decay_factor", 0.0, 1.0)
			freshness_full_grade_min = r.req_float("freshness_full_grade_min", 0.0, 100.0)
			freshness_raw_min = r.req_float("freshness_raw_min", 0.0, 100.0)
			if freshness_raw_min > freshness_full_grade_min:
				r.error("freshness_raw_min", "must be <= freshness_full_grade_min")
		&"quality":
			_read_grades(r)
		&"crops":
			fertility_per_fertilizer = r.req_float("fertility_per_fertilizer", 0.0, 100.0)
			fertility_irrigation_per_day = r.req_float("fertility_irrigation_per_day", 0.0, 100.0)
			fertility_low_threshold = r.req_float("fertility_low_threshold", 0.0, 100.0)
			fertility_low_yield = r.req_float("fertility_low_yield", 0.0, 1.0)
			plot_start_fertility = r.req_float("plot_start_fertility", 0.0, 100.0)
			field_moisture_hours = r.req_float("field_moisture_hours", 0.0, 1000.0, true)
			paddy_flood_hours = r.req_float("paddy_flood_hours", 0.0, 1000.0, true)
			well_reach_tiles = r.req_int("well_reach_tiles", 0, 64)
			stage_sprout_at = r.req_float("stage_sprout_at", 0.0, 1.0)
			stage_growing_at = r.req_float("stage_growing_at", 0.0, 1.0)
			if stage_growing_at < stage_sprout_at:
				r.error("stage_growing_at", "must be >= stage_sprout_at")
			regrow_start_progress = r.req_float("regrow_start_progress", 0.0, 0.99)
			overripe_after_hours = r.req_float("overripe_after_hours", 0.0, 1000.0)
			overripe_quality_hours = r.req_float("overripe_quality_hours", 0.0, 10000.0, true)
			overripe_full_grade_min = r.req_float("overripe_full_grade_min", 0.0, 100.0)
		&"livestock":
			temp_tolerance = r.req_float("temp_tolerance", 0.0, 40.0, true)
			temp_tolerance_condition = r.req_float("temp_tolerance_condition", 0.0, 1.0)
			livestock = LivestockTuning.read(r)
		&"storage":
			crate_units = r.req_int("crate_units", 1, 1000)
			spoiled_item = r.req_ref("spoiled_item", &"items")
		&"wages":
			var roles: ContentEntryReader = r.object("wage_per_day", true)
			if roles != null:
				for role: StringName in WAGE_ROLES:
					wage_per_day[role] = roles.req_int(String(role), 0)
				roles.finish()
			wage_skill_step = r.req_float("wage_skill_step", 0.0, 2.0)
		&"staff":
			staff = StaffTuning.read(r)
		&"kitchen":
			kitchen = KitchenTuning.read(r)
		_:
			var names: PackedStringArray = []
			for section: StringName in SECTIONS:
				names.append(String(section))
			r.error("", "unknown section (expected one of %s)" % ", ".join(names))
			return
	r.finish()


func _read_grades(r: ContentEntryReader) -> void:
	var grades: ContentEntryReader = r.object("grade_multipliers", true)
	if grades == null:
		return
	for grade: StringName in GRADES:
		grade_multipliers[grade] = grades.req_float(String(grade), 0.0, 10.0, true)
	grades.finish()


## The daily wage of a staff member of [param role] with [param skill] (1..5), in
## coins. 0 for roles without a wage (the Owner).
func wage_for(role: StringName, skill: int = 1) -> int:
	var base: int = wage_per_day.get(role, 0)
	return roundi(base * (1.0 + wage_skill_step * maxi(skill - 1, 0)))
