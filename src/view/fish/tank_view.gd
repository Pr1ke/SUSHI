class_name TankView
extends Node3D
## One fish tank as the player sees it (ART §7, TECH §5): the tank model, a
## [FishSchool] of min(count, 40) fish sized by their average weight, water
## tinted by clarity and nutrients, and pixel effects on sim events. Visual
## only: the sim stores a cohort, never single fish.
##
## [TanksView] creates one per tank and drives it: [method show_state] when the
## tank's state may have changed (an event, or a slow round-robin refresh),
## [method update_view] every frame (cheap smoothing and timers) and
## [method step_school] when its school gets a turn under the frame budget.
##
##     var view: TankView = TankView.create(tank_id, &"round_tank", 0, fx, seed)
##     view.show_state(tank_state, world.content)
##     view.on_event(&"fed", {})        # pellets, splash, bubbles, a frenzy
##
## Stressed fish swim slowly and desaturate (FishSchool). Murky water (low
## clarity, many nutrients) turns greener and hides the fish (water_tank's
## per-instance `murk`). A tank on a water supply shows a trickle of bubbles
## at its inlet; still water shows none.

## Tank model per building definition (only the round tank exists in M1).
const TANK_MODELS: Dictionary[StringName, String] = {&"round_tank": "tank_round"}
## Fish model and school style per species (ART §7). Unknown species fall back
## to salmon. TODO(data): move into species.json once a second species lands.
const SPECIES_LOOK: Dictionary[StringName, Array] = {&"salmon": ["fish_salmon", "cruise"]}
## Model geometry (asset_src/blender/tanks/tank_round.py): water surface,
## floor, inner radius, the hopper and the inlet spout, in the model's space.
const WATER_Y: float = 1.02
const FLOOR_Y: float = 0.30
const INNER_RADIUS: float = 0.86
const HOPPER: Vector3 = Vector3(0.78, 1.36, 0.42)
const FEED_POINT: Vector3 = Vector3(0.12, 1.02, 0.1)
const SPOUT: Vector3 = Vector3(-0.62, 1.02, -0.42)
## Fish length scale of a market-size fish (the model is 0.6 m long at 1).
const MARKET_SCALE: float = 0.9
## Smallest fish scale drawn (fry stay visible: about 4 pixels long at zoom 22).
const MIN_SCALE: float = 0.34
## Seconds of full feeding frenzy after a `fed` event, then the fade-out.
const FRENZY_HOLD: float = 2.6
const FRENZY_FADE: float = 1.4
## Seconds between frenzy splashes.
const FRENZY_SPLASH_EVERY: float = 0.22
## Seconds between inlet bubbles on a connected tank.
const INLET_BUBBLE_EVERY: float = 0.9
## How fast the drawn size, stress and murk follow the sim (per second).
const FOLLOW_RATE: float = 1.5
## Murk thresholds: clarity below the sea's and nutrients above NUTRIENT_CLEAR
## (0..100 scale) turn the water green; NUTRIENT_FULL is fully murky.
const NUTRIENT_CLEAR: float = 25.0
const NUTRIENT_FULL: float = 100.0

## Structure id of the tank (the sim's TankState.id).
var tank_id: int = 0
## The model, or an empty node when it is missing.
var model: Node3D = null
## The fish school (count 0 when the tank is empty).
var school: FishSchool = null
## Target values from the last show_state (the drawn ones follow smoothly).
var target_scale: float = MIN_SCALE
var target_stress: float = 0.0
var target_murk: float = 0.0
## Drawn values.
var murk: float = 0.0
## True when the tank has a water supply (inlet bubbles).
var connected: bool = false
## Seconds of school motion not yet simulated (the budget skipped it).
var pending_dt: float = 0.0
## Seconds left of the feeding frenzy (FRENZY_HOLD + FRENZY_FADE after `fed`).
var frenzy_left: float = 0.0
## World-space bounding sphere radius used for culling.
var cull_radius: float = 1.7

var _fx: TankFx = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _water_parts: Array[MeshInstance3D] = []
var _floor_parts: Array[MeshInstance3D] = []
var _species: StringName = &""
var _splash_t: float = 0.0
var _inlet_t: float = 0.0
var _shown_murk: float = -1.0


## Builds the view of tank [param id] (building [param def_id], [param quarter_turns]
## clockwise, as PlacedStructure.rotation). Effects go to [param fx] (may be
## null in tests); [param seed_value] seeds the school and the effects.
static func create(id: int, def_id: StringName, quarter_turns: int, fx: TankFx, seed_value: int) -> TankView:
	var view: TankView = TankView.new()
	view.name = "Tank_%d" % id
	view.tank_id = id
	view._fx = fx
	view._rng.seed = seed_value
	view.rotation.y = -float(quarter_turns) * PI * 0.5
	view._build(def_id, seed_value)
	return view


## True when a tank model exists for building [param def_id].
static func has_model(def_id: StringName) -> bool:
	return TANK_MODELS.has(def_id)


## Fish drawn for a cohort of [param fish] (TECH §5: at most 40).
static func school_size(fish: int) -> int:
	return clampi(fish, 0, FishSchool.MAX_FISH)


## Fish scale for an average weight of [param avg_kg] where market size is
## [param market_kg]: length grows with the cube root of weight.
static func fish_scale_for(avg_kg: float, market_kg: float) -> float:
	if market_kg <= 0.0:
		return MARKET_SCALE
	var length: float = pow(clampf(avg_kg / market_kg, 0.0, 1.0), 1.0 / 3.0)
	return MARKET_SCALE * maxf(length, MIN_SCALE / MARKET_SCALE)


## Murk 0..1 from [param clarity] (0..1, where [param clear_at] is clean sea
## water) and [param nutrients] (0..100): the worse of the two.
static func murk_for(clarity: float, nutrients: float, clear_at: float) -> float:
	var from_clarity: float = clampf((clear_at - clarity) / maxf(clear_at, 0.01), 0.0, 1.0)
	var from_nutrients: float = clampf((nutrients - NUTRIENT_CLEAR) / (NUTRIENT_FULL - NUTRIENT_CLEAR), 0.0, 1.0)
	return maxf(from_clarity, from_nutrients)


## Reads the tank's sim state: school size, fish scale, stress, murk, supply.
## [param content] gives the species weights and the clean-water clarity.
func show_state(t: TankState, content: ContentDB) -> void:
	if t == null:
		return
	connected = t.connected
	var clear_at: float = 0.8
	if content != null and content.balance() != null and content.balance().livestock != null:
		clear_at = content.balance().livestock.sea_clarity
	target_murk = murk_for(t.water.clarity, t.water.nutrients, clear_at)
	var c: Cohort = t.cohort
	if c == null or c.count <= 0:
		school.count = 0
		target_stress = 0.0
		return
	if c.species != _species:
		_set_species(c.species)
	var def: SpeciesDef = content.species(c.species) if content != null else null
	if def != null:
		target_scale = fish_scale_for(c.avg_weight_kg(def), def.market_weight_kg)
	else:
		target_scale = lerpf(MIN_SCALE, MARKET_SCALE, c.mean_size_fraction())
	var was_empty: bool = school.count == 0
	school.count = school_size(c.count)
	if was_empty:
		school.fish_scale = target_scale
	target_stress = clampf(c.stress, 0.0, 1.0)


## Reacts to a livestock event for this tank (LivestockSystem.EVENT_*).
func on_event(type: StringName, data: Dictionary) -> void:
	match type:
		LivestockSystem.EVENT_FED:
			_feed_fx()
		LivestockSystem.EVENT_HARVESTED:
			_harvest_fx(DataRead.as_int(data.get("fish", 0)))
		LivestockSystem.EVENT_STOCKED:
			_stock_fx()
		LivestockSystem.EVENT_WATER_CHANGED:
			_water_change_fx()


## Per-frame upkeep: smoothing toward the sim's values, the frenzy, the inlet
## bubbles. [param on_screen] false skips the effects nobody would see.
func update_view(dt: float, on_screen: bool) -> void:
	pending_dt = pending_dt + dt if school.count > 0 else 0.0
	var k: float = clampf(dt * FOLLOW_RATE, 0.0, 1.0)
	school.fish_scale = lerpf(school.fish_scale, target_scale, k)
	school.stress = lerpf(school.stress, target_stress, k)
	murk = lerpf(murk, target_murk, k)
	if absf(murk - _shown_murk) > 0.004:
		_apply_murk()
	if frenzy_left > 0.0:
		frenzy_left = maxf(frenzy_left - dt, 0.0)
		school.frenzy = clampf(frenzy_left / FRENZY_FADE, 0.0, 1.0)
		_splash_t -= dt
		if on_screen and _splash_t <= 0.0 and school.count > 0 and school.frenzy > 0.4:
			_splash_t = FRENZY_SPLASH_EVERY * _rng.randf_range(0.6, 1.4)
			@warning_ignore("integer_division")
			var n: int = 3 + mini(school.count / 5, 4)
			_emit_splash(FEED_POINT + Vector3(_rng.randf_range(-0.2, 0.2), 0.0, _rng.randf_range(-0.2, 0.2)),
					n, 0.85)
	if connected and on_screen:
		_inlet_t -= dt
		if _inlet_t <= 0.0:
			_inlet_t = INLET_BUBBLE_EVERY * _rng.randf_range(0.7, 1.3)
			if _fx != null:
				_fx.bubbles(to_global(Vector3(SPOUT.x, FLOOR_Y + 0.45, SPOUT.z)), 1, 0.06,
						global_position.y + WATER_Y - 0.03, _rng, 0.0)


## Jumps the drawn size, stress and murk to the sim's values (a fresh view
## shows the tank as it is, without fading in).
func snap_to_targets() -> void:
	school.fish_scale = target_scale
	school.stress = target_stress
	murk = target_murk
	_apply_murk()


## Moves the school by the time it has been waiting (capped, so a school that
## was off screen for a while does not jump).
func step_school(max_dt: float = 0.1) -> void:
	if pending_dt <= 0.0:
		return
	var dt: float = minf(pending_dt, max_dt)
	pending_dt = 0.0
	school.simulate(dt)


## Fish the school costs per step (TanksView's budget unit).
func school_cost() -> int:
	return school.count


func _build(def_id: StringName, seed_value: int) -> void:
	var model_name: String = TANK_MODELS.get(def_id, "tank_round")
	model = ModelLibrary.instantiate(model_name)
	add_child(model)
	var floor_part: Node3D = ModelLibrary.find_part(model, "floor")
	if floor_part != null:
		_floor_parts = ModelLibrary.mesh_instances(floor_part)
	var water_part: Node3D = ModelLibrary.find_part(model, "water")
	if water_part != null:
		_water_parts = ModelLibrary.mesh_instances(water_part)
	school = FishSchool.new()
	school.name = "School"
	school.auto_process = false
	school.count = 0
	school.radius = INNER_RADIUS - 0.16
	school.y_min = FLOOR_Y + 0.14
	school.y_max = WATER_Y - 0.1
	school.feed_point = FEED_POINT
	school.seed_value = seed_value
	school.fish_scale = MIN_SCALE
	add_child(school)
	_apply_murk()


func _set_species(species: StringName) -> void:
	_species = species
	var look: Array = SPECIES_LOOK.get(species, SPECIES_LOOK[&"salmon"])
	var fish_model: String = look[0]
	var style: String = look[1]
	school.style = style
	if school.model != fish_model:
		school.model = fish_model
		if school.multimesh != null:
			school.multimesh.mesh = ModelLibrary.mesh(fish_model)


func _apply_murk() -> void:
	_shown_murk = murk
	for mi: MeshInstance3D in _water_parts:
		mi.set_instance_shader_parameter(&"murk", murk)
	for mi: MeshInstance3D in _floor_parts:
		mi.set_instance_shader_parameter(&"caustics", 1.0 - murk * 0.85)
	school.set_instance_shader_parameter(&"caustics", 1.0 - murk * 0.85)


func _surface_y() -> float:
	return global_position.y + WATER_Y


func _emit_splash(local: Vector3, n: int, power: float, spread: float = 0.12) -> void:
	if _fx == null:
		return
	var at: Vector3 = to_global(Vector3(local.x, WATER_Y, local.z))
	_fx.splash(at, n, power, _rng, spread)


func _feed_fx() -> void:
	frenzy_left = FRENZY_HOLD + FRENZY_FADE
	_splash_t = 0.45
	if _fx == null:
		return
	_fx.pellets(to_global(HOPPER), to_global(FEED_POINT), 12, _rng)
	if school.count > 0:
		_fx.bubbles(to_global(Vector3(FEED_POINT.x, WATER_Y - 0.35, FEED_POINT.z)), 6, 0.25, _surface_y() - 0.03,
				_rng, 1.2)


func _harvest_fx(fish: int) -> void:
	if _fx == null:
		return
	var big: int = 10 + mini(fish, 10)
	_emit_splash(Vector3.ZERO, big, 1.25, 0.45)
	_fx.bubbles(to_global(Vector3(0.0, FLOOR_Y + 0.1, 0.0)), 10, 0.55, _surface_y() - 0.03, _rng, 0.8)
	_fx.sparkles(to_global(Vector3(0.0, WATER_Y + 0.35, 0.0)), 6, 1.1, _rng)


func _stock_fx() -> void:
	if _fx == null:
		return
	_emit_splash(Vector3(-0.1, 0.0, 0.1), 8, 0.8, 0.2)
	_fx.bubbles(to_global(Vector3(-0.1, WATER_Y - 0.3, 0.1)), 8, 0.35, _surface_y() - 0.03, _rng, 0.9)


func _water_change_fx() -> void:
	if _fx == null:
		return
	_emit_splash(SPOUT, 8, 0.9, 0.1)
	_fx.bubbles(to_global(Vector3(0.0, FLOOR_Y + 0.08, 0.0)), 14, 0.7, _surface_y() - 0.03, _rng, 1.5)
