class_name Cohort
extends RefCounted
## The fish in one container: one species, stocked together (GDD §8.2). Tracked
## as an aggregate, not as individual fish.
##
## [b]Size spread.[/b] Each fish grows at its own relative rate [i]g[/i]; the
## [member count] fish have rates spread evenly over [[member g_lo], [member g_hi]]
## (fish [i]i[/i], smallest first: [code]g_lo + (g_hi - g_lo) * (i + 0.5) / count[/code]).
## Fish [i]i[/i]'s size fraction is [code]min(1, progress * g_i)[/code]: 0 = a fry,
## 1 = market size (fish stop growing there). [member progress] is the shared
## growth clock: the median fish reaches market size at progress 1, which takes
## [member SpeciesDef.grow_days] at perfect conditions. Losses take the smallest
## fish ([method remove_smallest]), a harvest by size the largest
## ([method remove_largest]), and both keep the even spread.

## Species id ([code]data/species.json[/code]).
var species: StringName = &""
## Fish alive.
var count: int = 0
## Shared growth clock (see the class notes). Capped at [method max_progress].
var progress: float = 0.0
## Growth rate of the slowest fish.
var g_lo: float = 1.0
## Growth rate of the fastest fish.
var g_hi: float = 1.0
## Game minutes since stocking.
var age_min: float = 0.0
## Health, 0..1.
var health: float = 1.0
## Stress, 0..1.
var stress: float = 0.0
## Sum of the water condition × minutes over the cohort's life (for the grade).
var quality_sum: float = 0.0
## Minutes counted in [member quality_sum].
var quality_min: float = 0.0
## Minutes health has stayed under [member LivestockTuning.low_health] (0 when above).
var low_health_min: float = 0.0
## Fractional fish owed to the loss rate; whole fish die when it reaches 1.
var loss_accum: float = 0.0
## Minutes the fish have gone without enough feed (0 while fed).
var hunger_min: float = 0.0
## True while the cohort is sick (GDD §8.2).
var sick: bool = false
## True after a [code]stress_warning[/code] until stress falls back under half the warning level.
var stress_warned: bool = false


## A new cohort of [param p_count] fry of [param p_species], growth rates spread
## over 1 ± [param spread].
static func stocked(p_species: StringName, p_count: int, spread: float) -> Cohort:
	var c: Cohort = Cohort.new()
	c.species = p_species
	c.count = maxi(0, p_count)
	c.g_lo = 1.0 - spread
	c.g_hi = 1.0 + spread
	return c


## Progress at which every fish has reached market size; growth stops there.
func max_progress() -> float:
	return 1.0 / maxf(g_lo, 0.0001)


## Growth rate of fish [param i] (0 = smallest).
func rate_of(i: int) -> float:
	return g_lo + (g_hi - g_lo) * (float(i) + 0.5) / float(maxi(count, 1))


## Size fraction (0 = fry, 1 = market size) of fish [param i] (0 = smallest).
func size_fraction_of(i: int) -> float:
	return minf(1.0, progress * rate_of(i))


## The size fraction of every fish, smallest first.
func size_fractions() -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(count)
	for i: int in count:
		out[i] = size_fraction_of(i)
	return out


## Mean size fraction (0 = fry, 1 = all at market size). Views size fish with it.
func mean_size_fraction() -> float:
	if count <= 0:
		return 0.0
	var total: float = 0.0
	for i: int in count:
		total += size_fraction_of(i)
	return total / float(count)


## Weight in kg of a fish of [param def] at size [param fraction].
static func weight_at(def: SpeciesDef, fraction: float) -> float:
	return def.fry_weight_kg + (def.market_weight_kg - def.fry_weight_kg) * fraction


## Weight in kg of fish [param i] (0 = smallest).
func weight_of(def: SpeciesDef, i: int) -> float:
	return weight_at(def, size_fraction_of(i))


## Average weight per fish, kg.
func avg_weight_kg(def: SpeciesDef) -> float:
	return weight_at(def, mean_size_fraction())


## Total fish weight, kg.
func biomass_kg(def: SpeciesDef) -> float:
	return avg_weight_kg(def) * float(count)


## How many fish weigh at least [param min_kg].
func count_at_or_above(def: SpeciesDef, min_kg: float) -> int:
	var n: int = 0
	for i: int in range(count - 1, -1, -1):
		if weight_of(def, i) < min_kg - 0.000001:
			break
		n += 1
	return n


## Removes the [param k] smallest fish.
func remove_smallest(k: int) -> void:
	var n: int = clampi(k, 0, count)
	if n == 0:
		return
	if n < count:
		g_lo += float(n) * (g_hi - g_lo) / float(count)
	count -= n


## Removes the [param k] largest fish.
func remove_largest(k: int) -> void:
	var n: int = clampi(k, 0, count)
	if n == 0:
		return
	if n < count:
		g_hi -= float(n) * (g_hi - g_lo) / float(count)
	count -= n


## Lifetime average water condition (1.0 before any time has passed). With the
## feed quality (1.0 for plain pellets) it decides the grade.
func avg_condition() -> float:
	return quality_sum / quality_min if quality_min > 0.0 else 1.0


## The saved form.
func to_dict() -> Dictionary:
	return {
		"species": String(species), "count": count, "progress": ExactFloat.encode(progress),
		"g_lo": ExactFloat.encode(g_lo), "g_hi": ExactFloat.encode(g_hi), "age_min": ExactFloat.encode(age_min),
		"health": ExactFloat.encode(health), "stress": ExactFloat.encode(stress),
		"quality_sum": ExactFloat.encode(quality_sum), "quality_min": ExactFloat.encode(quality_min),
		"low_health_min": ExactFloat.encode(low_health_min), "loss_accum": ExactFloat.encode(loss_accum),
		"hunger_min": ExactFloat.encode(hunger_min),
		"sick": sick, "stress_warned": stress_warned,
	}


## Rebuilds a cohort from [method to_dict].
static func from_dict(data: Dictionary) -> Cohort:
	var c: Cohort = Cohort.new()
	c.species = DataRead.as_string_name(data.get("species"))
	c.count = DataRead.as_int(data.get("count"))
	c.progress = ExactFloat.decode(data.get("progress"))
	c.g_lo = ExactFloat.decode(data.get("g_lo"), 1.0)
	c.g_hi = ExactFloat.decode(data.get("g_hi"), 1.0)
	c.age_min = ExactFloat.decode(data.get("age_min"))
	c.health = ExactFloat.decode(data.get("health"), 1.0)
	c.stress = ExactFloat.decode(data.get("stress"))
	c.quality_sum = ExactFloat.decode(data.get("quality_sum"))
	c.quality_min = ExactFloat.decode(data.get("quality_min"))
	c.low_health_min = ExactFloat.decode(data.get("low_health_min"))
	c.loss_accum = ExactFloat.decode(data.get("loss_accum"))
	c.hunger_min = ExactFloat.decode(data.get("hunger_min"))
	c.sick = DataRead.as_bool(data.get("sick"))
	c.stress_warned = DataRead.as_bool(data.get("stress_warned"))
	return c
