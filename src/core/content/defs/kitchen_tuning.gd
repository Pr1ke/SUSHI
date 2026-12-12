class_name KitchenTuning
extends RefCounted
## The kitchen line tuning numbers (CONTENT §5 "Kitchen numbers (M1-11)",
## M1-11 design §2): the [code]kitchen[/code] section of
## [code]data/balance.json[/code], read into [member BalanceDef.kitchen]. Used
## by the pass, the stations and the servers (M1-11).

## Slots on the pass: plates wait here until a server takes them.
var pass_slots: int = 0
## Clean plates a restaurant starts with.
var start_clean_plates: int = 0
## Game minutes one dishwasher needs per plate.
var wash_minutes_per_plate: float = 0.0
## Plates one wash job washes.
var wash_batch: int = 0
## Dirty plates one clear trip carries.
var clear_batch: int = 0
## Feed a station input up to this many units of each ingredient its menu dishes use.
var station_stock_units: int = 0
## The rice cooker runs while the shari on the map is below this many units.
var shari_target: int = 0
## The rice cooker also needs the restaurant open, or opening within this many
## game minutes.
var prep_lead_minutes: int = 0
## Game minutes on the pass after which a plate drops one freshness step.
var pass_stale_minutes: float = 0.0
## Game minutes on the pass after which the plate is wasted.
var pass_waste_minutes: float = 0.0
## Plate quality per cook skill level above 1.
var cook_skill_quality_step: float = 0.0
## Equipment tier factor of a tier-1 station.
var station_tier_quality: float = 0.0
## Crates the waste bin's buffer holds.
var waste_bin_crates: int = 0


## Reads the kitchen section entry [param r] (the caller finishes the reader).
static func read(r: ContentEntryReader) -> KitchenTuning:
	var t: KitchenTuning = KitchenTuning.new()
	t.pass_slots = r.req_int("pass_slots", 1, 64)
	t.start_clean_plates = r.req_int("start_clean_plates", 0, 10000)
	t.wash_minutes_per_plate = r.req_float("wash_minutes_per_plate", 0.01, 60.0, true)
	t.wash_batch = r.req_int("wash_batch", 1, 100)
	t.clear_batch = r.req_int("clear_batch", 1, 100)
	t.station_stock_units = r.req_int("station_stock_units", 1, 1000)
	t.shari_target = r.req_int("shari_target", 0, 100000)
	t.prep_lead_minutes = r.req_int("prep_lead_minutes", 0, 10000)
	t.pass_stale_minutes = r.req_float("pass_stale_minutes", 0.01, 1000.0, true)
	t.pass_waste_minutes = r.req_float("pass_waste_minutes", 0.01, 10000.0, true)
	t.cook_skill_quality_step = r.req_float("cook_skill_quality_step", 0.0, 1.0)
	t.station_tier_quality = r.req_float("station_tier_quality", 0.0, 10.0)
	t.waste_bin_crates = r.req_int("waste_bin_crates", 1, 64)
	if t.pass_waste_minutes <= t.pass_stale_minutes:
		r.error("pass_waste_minutes", "must be > pass_stale_minutes")
	return t
