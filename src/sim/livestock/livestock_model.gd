class_name LivestockModel
extends RefCounted
## The livestock rules (GDD §8.2, CONTENT §2): water drift, feeding, needs,
## growth, stress, health, sickness and the bounded losses. Stateless: it
## advances a [TankState] by [code]dt[/code] game minutes. [LivestockSystem] calls
## it once per tick (0.12 min) and in 5-minute sub-steps during fast-forward.
##
## [b]Condition.[/b] Each need gives a factor 0..1 ([method need_factors]):
## temperature (1 inside the ideal range, linear to
## [member BalanceDef.temp_tolerance_condition] at [member BalanceDef.temp_tolerance] °C
## outside, 0 beyond), oxygen, nutrients, clarity and salinity (1 when the water
## type matches the species, else 0). The water condition is the [b]lowest[/b]
## factor, so the UI can name what limits growth. Growth per minute is
## [code]1 / (grow_days × 1440) × min(water condition, share of feed eaten) × feed quality[/code],
## capped at [member LivestockTuning.max_condition].
## [br][b]Stress[/b] rises with how unmet the needs are (hunger counts as fully
## unmet after [member LivestockTuning.hunger_grace_hours]) and falls while they
## are met. Stress above [member LivestockTuning.stress_health_threshold] lowers
## health. [b]Losses[/b] start only after health has stayed under
## [member LivestockTuning.low_health] for more than
## [member LivestockTuning.low_health_grace_hours], at up to
## [member LivestockTuning.max_loss_per_hour] of the fish per hour, smallest first.

## Names of the need factors, in [method need_factors] order.
const NEEDS: Array[StringName] = [&"temperature", &"oxygen", &"nutrients", &"clarity", &"salinity"]
## Cause named by a [code]stress_warning[/code] when the fish go hungry.
const CAUSE_HUNGER: StringName = &"hunger"
## Feed quality of plain feed. Better feed (later) raises growth and grade.
const FEED_QUALITY: float = 1.0

const _MIN_PER_DAY: float = 1440.0
const _MIN_PER_HOUR: float = 60.0
const _EPS: float = 0.000001


## Advances [param tank] by [param dt] game minutes. [param growth_scale] scales
## growth (1 live, [member LivestockTuning.ff_efficiency] in fast-forward).
static func advance(world: SimWorld, tank: TankState, dt: float, growth_scale: float) -> void:
	var balance: BalanceDef = world.content.balance()
	var tuning: LivestockTuning = balance.livestock
	var bdef: BuildingDef = world.content.building(tank.def_id)
	var volume: float = bdef.volume_m3 if bdef != null and bdef.volume_m3 > 0.0 else 1.0
	var draw_lpm: float = bdef.draw_lpm if bdef != null else 0.0
	var c: Cohort = tank.cohort
	var sp: SpeciesDef = world.content.species(c.species) if c != null else null
	if c != null and (sp == null or c.count <= 0):
		sp = null
	var eaten: float = 0.0
	var fed_share: float = 1.0
	var biomass: float = 0.0
	if sp != null:
		biomass = c.biomass_kg(sp)
		if not sp.feed_item.is_empty():
			var need: float = float(c.count) * sp.feed_per_day * dt / _MIN_PER_DAY
			eaten = minf(need, tank.feed)
			tank.feed = maxf(tank.feed - eaten, 0.0)
			if tank.feed < _EPS:
				tank.feed = 0.0
			fed_share = eaten / need if need > 0.0 else 1.0
	update_water(tank, tuning, volume, draw_lpm, biomass, eaten, dt)
	if sp != null:
		_update_cohort(world, tank, sp, balance, dt, fed_share, growth_scale)


## Moves [param tank]'s water one step: exchange with the source at
## draw ÷ volume per minute when connected, temperature and oxygen toward the
## air ([member LivestockTuning.still_exchange_per_hour]), oxygen used by
## [param biomass_kg] of fish, and waste from [param eaten] feed units.
static func update_water(tank: TankState, tuning: LivestockTuning, volume: float, draw_lpm: float,
		biomass_kg: float, eaten: float, dt: float) -> void:
	var w: TankWater = tank.water
	var src: TankWater = tank.source
	var r: float = draw_lpm / (volume * 1000.0) if tank.connected else 0.0
	var k: float = tuning.still_exchange_per_hour / _MIN_PER_HOUR
	var t_src: float = src.temp_c if tank.connected else w.temp_c
	w.temp_c += (r * (t_src - w.temp_c) + k * (tuning.ambient_temp_c - w.temp_c)) * dt
	var o_use: float = tuning.oxygen_use_per_kg_hour * biomass_kg / volume / _MIN_PER_HOUR
	w.oxygen += ((r + k) * (tuning.source_oxygen - w.oxygen) - o_use) * dt
	w.oxygen = maxf(w.oxygen, 0.0)
	w.nutrients += -r * w.nutrients * dt + tuning.nutrients_per_feed * eaten / volume
	w.nutrients = clampf(w.nutrients, 0.0, 100.0)
	var c_src: float = src.clarity if tank.connected else w.clarity
	w.clarity += r * (c_src - w.clarity) * dt - tuning.clarity_loss_per_feed * eaten / volume
	w.clarity = clampf(w.clarity, 0.0, 1.0)
	w.pathogens += (-r * w.pathogens + tuning.pathogen_growth_per_hour / _MIN_PER_HOUR * w.nutrients / 100.0) * dt
	w.pathogens = clampf(w.pathogens, 0.0, 1.0)
	if tank.connected:
		w.salinity = src.salinity


## The need factors (0..1) of [param sp] in [param w], in [constant NEEDS] order.
static func need_factors(sp: SpeciesDef, w: TankWater, balance: BalanceDef) -> PackedFloat32Array:
	var tuning: LivestockTuning = balance.livestock
	return PackedFloat32Array([
		temperature_factor(sp, w.temp_c, balance),
		oxygen_factor(sp, w.oxygen, tuning),
		nutrient_factor(sp, w.nutrients, tuning),
		clarity_factor(w.clarity, tuning),
		1.0 if w.salinity == sp.water else 0.0,
	])


## Temperature factor (CONTENT §2): 1 inside the ideal range, falling linearly to
## [member BalanceDef.temp_tolerance_condition] at [member BalanceDef.temp_tolerance]
## °C outside it, and 0 beyond that.
static func temperature_factor(sp: SpeciesDef, temp_c: float, balance: BalanceDef) -> float:
	var off: float = maxf(sp.temp_min - temp_c, temp_c - sp.temp_max)
	if off <= 0.0:
		return 1.0
	if off > balance.temp_tolerance + _EPS:
		return 0.0
	return lerpf(1.0, balance.temp_tolerance_condition, minf(off / balance.temp_tolerance, 1.0))


## Oxygen factor: 1 at or above the species' minimum, 0 at
## [member LivestockTuning.oxygen_tolerance] mg/L below it.
static func oxygen_factor(sp: SpeciesDef, oxygen: float, tuning: LivestockTuning) -> float:
	return clampf(1.0 - (sp.min_oxygen - oxygen) / tuning.oxygen_tolerance, 0.0, 1.0)


## Nutrient factor: 1 up to the species' maximum, 0 at
## [member LivestockTuning.nutrient_tolerance] above it.
static func nutrient_factor(sp: SpeciesDef, nutrients: float, tuning: LivestockTuning) -> float:
	return clampf(1.0 - (nutrients - sp.max_nutrients) / tuning.nutrient_tolerance, 0.0, 1.0)


## Clarity factor: 1 at or above [member LivestockTuning.min_clarity], falling to
## [member LivestockTuning.clarity_zero_condition] at clarity 0.
static func clarity_factor(clarity: float, tuning: LivestockTuning) -> float:
	if clarity >= tuning.min_clarity:
		return 1.0
	return lerpf(tuning.clarity_zero_condition, 1.0, clampf(clarity / tuning.min_clarity, 0.0, 1.0))


## Index into [constant NEEDS] of the lowest factor (the first one on a tie).
static func limiting_need(factors: PackedFloat32Array) -> int:
	var best: int = 0
	for i: int in range(1, factors.size()):
		if factors[i] < factors[best]:
			best = i
	return best


static func _update_cohort(world: SimWorld, tank: TankState, sp: SpeciesDef, balance: BalanceDef,
		dt: float, fed_share: float, growth_scale: float) -> void:
	var tuning: LivestockTuning = balance.livestock
	var c: Cohort = tank.cohort
	var factors: PackedFloat32Array = need_factors(sp, tank.water, balance)
	var worst: int = limiting_need(factors)
	var water_cond: float = factors[worst]
	var growth_cond: float = clampf(minf(water_cond, fed_share) * FEED_QUALITY, 0.0, tuning.max_condition)
	c.progress = minf(c.progress + dt / (sp.grow_days * _MIN_PER_DAY) * growth_cond * growth_scale,
			c.max_progress())
	c.age_min += dt
	c.quality_sum += water_cond * dt
	c.quality_min += dt
	c.hunger_min = 0.0 if fed_share >= 1.0 - _EPS else c.hunger_min + dt
	var unmet: float = 1.0 - water_cond
	var cause: StringName = NEEDS[worst]
	if c.hunger_min > tuning.hunger_grace_hours * _MIN_PER_HOUR:
		unmet = 1.0
		cause = CAUSE_HUNGER
	var hours: float = dt / _MIN_PER_HOUR
	if unmet > _EPS:
		c.stress = minf(c.stress + tuning.stress_rise_per_hour * unmet * hours, 1.0)
	else:
		c.stress = maxf(c.stress - tuning.stress_recovery_per_hour * hours, 0.0)
	if not c.stress_warned and c.stress >= tuning.stress_warning:
		c.stress_warned = true
		world.events.push(LivestockSystem.EVENT_STRESS_WARNING, tank.id, {"map": String(tank.map_id),
				"species": String(c.species), "stress": c.stress, "cause": String(cause)})
	elif c.stress_warned and c.stress < tuning.stress_warning * 0.5:
		c.stress_warned = false
	_update_health(world, tank, tuning, hours)
	_update_losses(world, tank, tuning, dt)


static func _update_health(world: SimWorld, tank: TankState, tuning: LivestockTuning, hours: float) -> void:
	var c: Cohort = tank.cohort
	var thr: float = tuning.stress_health_threshold
	if c.stress > thr:
		c.health -= tuning.health_loss_per_hour * (c.stress - thr) / (1.0 - thr) * hours
	elif not c.sick:
		c.health += tuning.health_recovery_per_hour * hours
	var pathogenic: bool = tank.water.pathogens > tuning.sickness_pathogens_above
	if c.sick:
		c.health -= tuning.sick_health_loss_per_hour * hours
		if not pathogenic:
			c.sick = false
	elif pathogenic and c.health < tuning.sickness_health_below and tuning.sickness_chance_per_hour > 0.0:
		if world.rng(LivestockSystem.RNG_STREAM).randf() < tuning.sickness_chance_per_hour * hours:
			c.sick = true
			world.events.push(LivestockSystem.EVENT_SICK, tank.id, {"map": String(tank.map_id),
					"species": String(c.species), "pathogens": tank.water.pathogens})
	c.health = clampf(c.health, 0.0, 1.0)


static func _update_losses(world: SimWorld, tank: TankState, tuning: LivestockTuning, dt: float) -> void:
	var c: Cohort = tank.cohort
	if c.health >= tuning.low_health:
		c.low_health_min = 0.0
		c.loss_accum = 0.0
		return
	c.low_health_min += dt
	if c.low_health_min <= tuning.low_health_grace_hours * _MIN_PER_HOUR:
		return
	var severity: float = clampf(1.0 - c.health / tuning.low_health, 0.0, 1.0)
	c.loss_accum += tuning.max_loss_per_hour * severity * float(c.count) * dt / _MIN_PER_HOUR
	var n: int = mini(floori(c.loss_accum), c.count)
	if n <= 0:
		return
	c.loss_accum -= float(n)
	c.remove_smallest(n)
	LivestockSystem.note_lost(world, tank, n, &"health")
