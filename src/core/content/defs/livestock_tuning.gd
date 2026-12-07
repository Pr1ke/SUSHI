class_name LivestockTuning
extends RefCounted
## The livestock model's tuning numbers (GDD §8.2, CONTENT §2 "Livestock model"):
## the [code]livestock[/code] section of [code]data/balance.json[/code], read
## into [member BalanceDef.livestock]. [member BalanceDef.temp_tolerance] and
## [member BalanceDef.temp_tolerance_condition] (CONTENT §2 "Need tolerances")
## stay on [BalanceDef] itself.
##
## Rates are per game hour; fractions are 0..1. The water numbers are a
## placeholder until M2-01's water networks replace them (see [LivestockSystem]).

# --- needs -----------------------------------------------------------------------
## mg/L below the species' minimum oxygen at which the oxygen condition reaches 0
## (it falls linearly from 1 at the minimum).
var oxygen_tolerance: float = 0.0
## Nutrient points above the species' maximum at which the nutrient condition
## reaches 0 (linear from 1 at the maximum).
var nutrient_tolerance: float = 0.0
## Water clarity (0..1) at or above which the clarity condition is 1.
var min_clarity: float = 0.0
## Clarity condition at clarity 0 (linear up to 1 at [member min_clarity]).
var clarity_zero_condition: float = 0.0
## Upper bound of the condition multiplier (GDD §8.2: 0–1.2). Ideal water with
## plain feed gives 1.0; the headroom is for better feed later.
var max_condition: float = 0.0
## Game hours without feed before hunger counts as an unmet need (GDD §14).
var hunger_grace_hours: float = 0.0

# --- stress and health ----------------------------------------------------------
## Stress gained per hour while needs are fully unmet (scaled by how unmet).
var stress_rise_per_hour: float = 0.0
## Stress lost per hour while every need is met.
var stress_recovery_per_hour: float = 0.0
## Stress at which [code]stress_warning[/code] fires ("the first sign of stress").
var stress_warning: float = 0.0
## Stress above which health falls.
var stress_health_threshold: float = 0.0
## Health lost per hour at stress 1 (scaled from 0 at the threshold).
var health_loss_per_hour: float = 0.0
## Health regained per hour while stress is under the threshold and the fish aren't sick.
var health_recovery_per_hour: float = 0.0
## Health under which the loss window runs (GDD §8.2: 20%).
var low_health: float = 0.0
## Game hours health must stay under [member low_health] before any fish die (GDD: 2).
var low_health_grace_hours: float = 0.0
## Largest share of a cohort lost per game hour (GDD: 5%), reached at health 0.
var max_loss_per_hour: float = 0.0
## Sickness can start only below this health...
var sickness_health_below: float = 0.0
## ...and above this pathogen level (0..1). Sickness ends when pathogens fall back under it.
var sickness_pathogens_above: float = 0.0
## Chance per game hour that sickness starts while both hold.
var sickness_chance_per_hour: float = 0.0
## Extra health lost per hour while sick.
var sick_health_loss_per_hour: float = 0.0

# --- growth, capacity and quality ---------------------------------------------
## Fish in one cohort grow at 1 ± this relative rate, so sizes spread out and a
## partial harvest by size has something to pick.
var size_spread: float = 0.0
## Container volume (m³) that [member SpeciesDef.tank_capacity] refers to (the round tank).
var capacity_reference_volume_m3: float = 0.0
## Feed units a tank's hopper holds.
var tank_feed_capacity: int = 0
## Lowest quality score (lifetime average condition × feed quality) for each
## grade above C: keys B, A, S.
var grade_thresholds: Dictionary[StringName, float] = {}
## Output multiplier of fast-forward and offline catch-up (CONTENT §1, TECH §7).
var ff_efficiency: float = 0.0

# --- water placeholder (until M2-01) ------------------------------------------
## Sea water temperature, °C (the sea intake's own temperature follows the season from M5).
var sea_temp_c: float = 0.0
## Air temperature that still water drifts toward, °C (weather comes in M5).
var ambient_temp_c: float = 0.0
## Dissolved oxygen of source water and of still water at the surface, mg/L.
var source_oxygen: float = 0.0
## Clarity of sea water (plankton) and of well water.
var sea_clarity: float = 0.0
## Clarity of well (fresh) water.
var well_clarity: float = 0.0
## Share per hour by which still water's temperature and oxygen drift toward the air's.
var still_exchange_per_hour: float = 0.0
## Oxygen used per hour, mg/L, per kg of fish per m³ of water.
var oxygen_use_per_kg_hour: float = 0.0
## Nutrient points added per feed unit eaten, per m³ of water.
var nutrients_per_feed: float = 0.0
## Clarity lost per feed unit eaten, per m³ of water.
var clarity_loss_per_feed: float = 0.0
## Pathogens gained per hour at nutrients 100 (scales with nutrients).
var pathogen_growth_per_hour: float = 0.0
## Share of a tank's water replaced by one manual water change.
var water_change_fraction: float = 0.0


## The grade index (0 = C .. 3 = S, see [constant BalanceDef.GRADES]) of [param score].
func grade_for(score: float) -> int:
	var grade: int = 0
	for i: int in range(1, BalanceDef.GRADES.size()):
		if score >= grade_thresholds.get(BalanceDef.GRADES[i], INF):
			grade = i
	return grade


## Reads the livestock fields of the balance section [param r] (the caller
## finishes the reader).
static func read(r: ContentEntryReader) -> LivestockTuning:
	var t: LivestockTuning = LivestockTuning.new()
	t.oxygen_tolerance = r.req_float("oxygen_tolerance", 0.0, 20.0, true)
	t.nutrient_tolerance = r.req_float("nutrient_tolerance", 0.0, 100.0, true)
	t.min_clarity = r.req_float("min_clarity", 0.0, 1.0, true)
	t.clarity_zero_condition = r.req_float("clarity_zero_condition", 0.0, 1.0)
	t.max_condition = r.req_float("max_condition", 1.0, 2.0)
	t.hunger_grace_hours = r.req_float("hunger_grace_hours", 0.0, 240.0)
	t.stress_rise_per_hour = r.req_float("stress_rise_per_hour", 0.0, 10.0, true)
	t.stress_recovery_per_hour = r.req_float("stress_recovery_per_hour", 0.0, 10.0, true)
	t.stress_warning = r.req_float("stress_warning", 0.0, 1.0, true)
	t.stress_health_threshold = r.req_float("stress_health_threshold", 0.0, 0.99)
	t.health_loss_per_hour = r.req_float("health_loss_per_hour", 0.0, 10.0, true)
	t.health_recovery_per_hour = r.req_float("health_recovery_per_hour", 0.0, 10.0)
	t.low_health = r.req_float("low_health", 0.0, 1.0, true)
	t.low_health_grace_hours = r.req_float("low_health_grace_hours", 0.0, 240.0)
	t.max_loss_per_hour = r.req_float("max_loss_per_hour", 0.0, 1.0)
	t.sickness_health_below = r.req_float("sickness_health_below", 0.0, 1.0)
	t.sickness_pathogens_above = r.req_float("sickness_pathogens_above", 0.0, 1.0)
	t.sickness_chance_per_hour = r.req_float("sickness_chance_per_hour", 0.0, 1.0)
	t.sick_health_loss_per_hour = r.req_float("sick_health_loss_per_hour", 0.0, 10.0)
	t.size_spread = r.req_float("size_spread", 0.0, 0.5)
	t.capacity_reference_volume_m3 = r.req_float("capacity_reference_volume_m3", 0.0, 1000000.0, true)
	t.tank_feed_capacity = r.req_int("tank_feed_capacity", 1)
	t._read_grade_thresholds(r)
	t.ff_efficiency = r.req_float("ff_efficiency", 0.0, 1.0, true)
	t.sea_temp_c = r.req_float("sea_temp_c", -5.0, 40.0)
	t.ambient_temp_c = r.req_float("ambient_temp_c", -20.0, 50.0)
	t.source_oxygen = r.req_float("source_oxygen", 0.0, 20.0, true)
	t.sea_clarity = r.req_float("sea_clarity", 0.0, 1.0)
	t.well_clarity = r.req_float("well_clarity", 0.0, 1.0)
	t.still_exchange_per_hour = r.req_float("still_exchange_per_hour", 0.0, 10.0)
	t.oxygen_use_per_kg_hour = r.req_float("oxygen_use_per_kg_hour", 0.0, 10.0)
	t.nutrients_per_feed = r.req_float("nutrients_per_feed", 0.0, 1000.0)
	t.clarity_loss_per_feed = r.req_float("clarity_loss_per_feed", 0.0, 10.0)
	t.pathogen_growth_per_hour = r.req_float("pathogen_growth_per_hour", 0.0, 10.0)
	t.water_change_fraction = r.req_float("water_change_fraction", 0.0, 1.0, true)
	return t


func _read_grade_thresholds(r: ContentEntryReader) -> void:
	var nested: ContentEntryReader = r.object("grade_thresholds", true)
	if nested == null:
		return
	var previous: float = -INF
	for i: int in range(1, BalanceDef.GRADES.size()):
		var grade: StringName = BalanceDef.GRADES[i]
		var value: float = nested.req_float(String(grade), 0.0, 10.0)
		if value < previous:
			nested.error(String(grade), "must be >= the threshold of the grade below")
		previous = value
		grade_thresholds[grade] = value
	nested.finish()
