extends GutTest
## M1-01: the livestock numbers in data match CONTENT §1 and §2 ("Weights",
## "Livestock model"), and a broken grade threshold order is reported.

var db: ContentDB


func before_all() -> void:
	db = ContentDB.load_all()


func test_salmon_weights_content_2() -> void:
	var s: SpeciesDef = db.species(&"salmon")
	assert_eq([s.fry_weight_kg, s.market_weight_kg], [0.1, 4.0])


func test_livestock_model_numbers_content_2() -> void:
	var t: LivestockTuning = db.balance().livestock
	assert_eq([t.oxygen_tolerance, t.nutrient_tolerance, t.min_clarity, t.clarity_zero_condition, t.max_condition],
			[3.0, 30.0, 0.4, 0.5, 1.2])
	assert_eq(t.hunger_grace_hours, 24.0)
	assert_eq([t.stress_rise_per_hour, t.stress_recovery_per_hour, t.stress_warning, t.stress_health_threshold],
			[0.25, 0.1, 0.1, 0.5])
	assert_eq([t.health_loss_per_hour, t.health_recovery_per_hour], [0.2, 0.05])
	assert_eq([t.low_health, t.low_health_grace_hours, t.max_loss_per_hour], [0.2, 2.0, 0.05], "GDD 8.2")
	assert_eq([t.sickness_health_below, t.sickness_pathogens_above, t.sickness_chance_per_hour,
			t.sick_health_loss_per_hour], [0.5, 0.3, 0.1, 0.1])
	assert_eq([t.size_spread, t.capacity_reference_volume_m3, t.tank_feed_capacity], [0.05, 2.0, 40])
	assert_eq([t.grade_for(0.84), t.grade_for(0.85), t.grade_for(1.0), t.grade_for(1.05), t.grade_for(1.15)],
			[0, 1, 1, 2, 3])
	assert_eq(t.ff_efficiency, 0.85, "CONTENT 1 catch-up factor")
	assert_eq([t.sea_temp_c, t.ambient_temp_c, t.source_oxygen, t.sea_clarity, t.well_clarity],
			[12.0, 18.0, 9.0, 0.8, 1.0])
	assert_eq([t.still_exchange_per_hour, t.oxygen_use_per_kg_hour, t.nutrients_per_feed, t.clarity_loss_per_feed,
			t.pathogen_growth_per_hour, t.water_change_fraction], [0.06, 0.0126, 20.0, 0.15, 0.1, 0.5])


func test_grade_thresholds_must_rise() -> void:
	var texts: Dictionary[String, String] = ContentLoader.read_dir(ContentDB.DATA_DIR)
	texts["balance.json"] = texts["balance.json"].replace(
			"\"grade_thresholds\": {\"B\": 0.85, \"A\": 1.05, \"S\": 1.15}",
			"\"grade_thresholds\": {\"B\": 0.85, \"A\": 0.8, \"S\": 1.15}")
	var bad: ContentDB = ContentDB.from_texts(texts)
	assert_eq(bad.error_lines(), PackedStringArray([
		"balance.json [livestock] grade_thresholds.A: must be >= the threshold of the grade below"]))
