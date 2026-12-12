extends GutTest
## Every number in the seeded M1 data matches docs/CONTENT.md (M0-03 acceptance).
## Each expected value below is copied from CONTENT; the section is named on each
## test. When a number is tuned in data, update CONTENT and this test together.

var db: ContentDB


func before_all() -> void:
	db = ContentDB.load_all()


func _amounts(list: Array[ItemAmount]) -> Array:
	var out: Array = []
	for a: ItemAmount in list:
		out.append([String(a.item), a.qty, a.chance])
	return out


func test_key_numbers() -> void:
	var salmon: SpeciesDef = db.species(&"salmon")
	assert_eq(salmon.grow_days, 3.0, "salmon grows in 3 days")
	assert_eq(salmon.tank_capacity, 20, "20 salmon per round tank")
	assert_eq(db.recipe(&"fillet_salmon").output_qty(&"salmon_portion"), 12, "12 portions per salmon")
	assert_eq(db.crop(&"rice").grow_days, 2.0, "rice grows in 2 days")
	assert_eq(db.dish(&"salmon_nigiri").base_price, 240, "salmon nigiri costs 240")
	assert_eq(db.balance().starting_coins, 20000, "the game starts with 20,000 coins")


func test_the_m1_subset_and_nothing_else() -> void:
	assert_eq(db.ids(&"species"), [&"salmon"] as Array[StringName])
	assert_eq(db.ids(&"crops"), [&"cucumber", &"rice", &"shiso"] as Array[StringName])
	assert_eq(db.ids(&"machines"),
			[&"fillet_station", &"maki_station", &"nigiri_station", &"rice_cooker", &"rice_mill"] as Array[StringName])
	assert_eq(db.ids(&"recipes"), [&"cook_shari", &"fillet_salmon", &"mill_rice"] as Array[StringName])
	assert_eq(db.ids(&"buildings"), [&"cold_storage", &"counter", &"door", &"export_dock", &"field_plot", &"fridge",
			&"import_hatch", &"paddy_plot", &"pass",
			&"pipe", &"round_tank", &"sea_intake", &"shack", &"storage_shelf", &"supply_crate", &"table_2", &"wash_station", &"waste_bin",
			&"well_pump"] as Array[StringName], "M0-05 added the farm placeables, M1-09 the interior pieces, M1-17 the dock and hatch")
	assert_eq(db.ids(&"maps"), [&"farm", &"shack"] as Array[StringName])
	assert_eq(db.ids(&"surfaces"), [&"plaster", &"stone_tiles", &"wood_boards", &"wood_panel"] as Array[StringName])
	assert_eq(db.ids(&"dishes"), [&"kappa_maki", &"salmon_nigiri"] as Array[StringName], "tamago_nigiri moved to K1 in M1-11")
	assert_eq(db.ids(&"customers"), [&"family", &"local", &"office"] as Array[StringName])
	assert_eq(db.ids(&"styles"), [&"kawaii", &"modern", &"neon_night", &"seaside", &"traditional"] as Array[StringName])
	assert_eq(db.ids(&"items"), [&"compost", &"cucumber", &"egg", &"feed_pellet", &"fish_scraps", &"nori_sheet", &"paddy_rice",
			&"rice", &"rice_bran", &"rice_vinegar", &"salmon", &"salmon_portion", &"salmon_roe", &"shari", &"shiso",
			&"sugar"] as Array[StringName])
	assert_eq(db.all_decor().size(), 0, "no decor in CONTENT yet")
	assert_eq(db.all_research().size(), 0, "research arrives in M3")


func test_species_salmon_content_2() -> void:
	var s: SpeciesDef = db.species(&"salmon")
	assert_eq(s.water, &"salt")
	assert_eq([s.temp_min, s.temp_max], [8.0, 14.0], "ideal 8-14 C")
	assert_eq(s.feed_item, &"feed_pellet")
	assert_eq(s.feed_per_day, 1.0, "1 pellet per fish per day")
	assert_eq(s.fry_cost, 60)
	assert_eq(s.min_oxygen, 7.0, "salmon needs >= 7 mg/L")
	assert_eq(s.max_nutrients, 60.0, "nutrients below 60")
	assert_eq(s.harvest_item, &"salmon")
	assert_eq(s.unlock, &"start")


func test_recipes_content_2_and_4() -> void:
	assert_eq(_amounts(db.recipe(&"fillet_salmon").inputs), [["salmon", 1, 1.0]])
	assert_eq(_amounts(db.recipe(&"fillet_salmon").outputs),
			[["salmon_portion", 12, 1.0], ["fish_scraps", 2, 1.0], ["salmon_roe", 3, 0.3]],
			"12 portions, 2 scraps, 30% of fish give 3 roe")
	assert_eq(_amounts(db.recipe(&"mill_rice").inputs), [["paddy_rice", 10, 1.0]])
	assert_eq(_amounts(db.recipe(&"mill_rice").outputs), [["rice", 8, 1.0], ["rice_bran", 2, 1.0]])
	assert_eq(_amounts(db.recipe(&"cook_shari").inputs), [["rice", 2, 1.0], ["rice_vinegar", 1, 1.0]])
	assert_eq(_amounts(db.recipe(&"cook_shari").outputs), [["shari", 10, 1.0]])


func test_crops_content_3() -> void:
	var rice: CropDef = db.crop(&"rice")
	assert_eq([rice.grow_days, rice.yield_per_tile, rice.regrows, rice.max_harvests, rice.fertility_cost],
			[2.0, 6, false, 0, 6])
	assert_eq(rice.yield_item, &"paddy_rice")
	assert_eq(rice.nutrient_bonus, 0.25, "nutrient bonus +25%")
	assert_eq(rice.water, &"flooded_fresh")
	assert_eq(rice.plots, [&"paddy"] as Array[StringName])
	var cucumber: CropDef = db.crop(&"cucumber")
	assert_eq([cucumber.grow_days, cucumber.yield_per_tile, cucumber.regrows, cucumber.max_harvests,
			cucumber.fertility_cost], [1.0, 4, true, 3, 10])
	var shiso: CropDef = db.crop(&"shiso")
	assert_eq([shiso.grow_days, shiso.yield_per_tile, shiso.regrows, shiso.max_harvests, shiso.fertility_cost],
			[1.0, 6, true, 0, 10])
	assert_eq(shiso.plots, [&"field", &"herb_box"] as Array[StringName])


func test_machines_content_4_and_5() -> void:
	var rows: Dictionary = {
		# id: [size, minutes, operator, running cost per hour, cost]
		"fillet_station": [Vector2i(2, 1), 10.0, true, 0, 1500],
		"rice_mill": [Vector2i(2, 2), 30.0, true, 20, 3000],
		"rice_cooker": [Vector2i(1, 1), 40.0, true, 0, 2000],
		"nigiri_station": [Vector2i(2, 1), 1.5, true, 0, 2500],
		"maki_station": [Vector2i(2, 1), 2.0, true, 0, 2500],
	}
	for id: String in rows:
		var m: MachineDef = db.machine(StringName(id))
		var expected: Array = rows[id]
		assert_eq([m.size, m.minutes, m.needs_operator, m.running_cost_per_hour, m.cost], expected, id)
	assert_eq(db.machine(&"fillet_station").recipe_group, &"fillet")
	assert_eq(db.machine(&"rice_mill").recipe_group, &"rice_mill")
	assert_eq(db.item(&"shari").hold_hours, 3.0, "sushi rice holds 3 game hours")
	# M1-11: operator role and the operator part of a batch.
	for id: String in ["fillet_station", "rice_mill"]:
		var m: MachineDef = db.machine(StringName(id))
		assert_eq(m.operator_role, &"processor", id + ": no role in the data defaults to processor")
		assert_eq(m.operator_minutes, m.minutes, id + ": defaults to the full batch")
	for id: String in ["rice_cooker", "nigiri_station", "maki_station"]:
		assert_eq(db.machine(StringName(id)).operator_role, &"cook", id)
	var cooker: MachineDef = db.machine(&"rice_cooker")
	assert_eq([cooker.operator_minutes, cooker.minutes], [2.0, 40.0], "a cook loads the rice cooker 2 min, then it runs alone")


func test_buildings_content_13() -> void:
	assert_eq(db.building(&"counter").seats, 4, "a 4-seat counter")
	assert_eq(db.building(&"fridge").storage, &"cold")
	assert_false(db.building(&"counter").has_cost(), "CONTENT has no counter price yet")


func test_interior_pieces_content_5() -> void:
	var rows: Dictionary = {
		# id: [kind, size, cost (-1 = no price in CONTENT), seats]
		"pass": [&"pass", Vector2i(3, 1), 1000, 0],
		"wash_station": [&"wash", Vector2i(2, 1), 1000, 0],
		"waste_bin": [&"waste", Vector2i(1, 1), 200, 0],
		"table_2": [&"seating", Vector2i(3, 1), -1, 2],
		"counter": [&"seating", Vector2i(4, 2), -1, 4],
		"fridge": [&"storage", Vector2i(1, 1), 1200, 0],
		"door": [&"door", Vector2i(1, 1), -1, 0],
	}
	for id: String in rows:
		var b: BuildingDef = db.building(StringName(id))
		var expected: Array = rows[id]
		assert_eq([b.kind, b.size, b.cost, b.seats], expected, id)
		assert_eq(b.category, &"restaurant", id)
	assert_true(db.building(&"door").fixed, "the front door is part of the room")
	assert_eq(db.building(&"door").placement.terrain, [&"wall"] as Array[StringName], "doors sit in a wall")
	assert_eq(db.default_surface(&"floor").id, &"wood_boards")
	assert_eq(db.default_surface(&"wall").id, &"plaster")


func test_dishes_content_7() -> void:
	var nigiri: DishDef = db.dish(&"salmon_nigiri")
	assert_eq(_amounts(nigiri.ingredients), [["salmon_portion", 1, 1.0], ["shari", 1, 1.0]])
	assert_eq([nigiri.station, nigiri.base_price], [&"nigiri", 240])
	assert_eq(nigiri.tags, [&"raw", &"popular", &"kid"] as Array[StringName])
	var kappa: DishDef = db.dish(&"kappa_maki")
	assert_eq(_amounts(kappa.ingredients), [["cucumber", 1, 1.0], ["nori_sheet", 1, 1.0], ["shari", 1, 1.0]])
	assert_eq([kappa.station, kappa.base_price], [&"maki", 120])
	assert_null(db.dish(&"tamago_nigiri"), "tamago_nigiri moved to K1 in M1-11; its CONTENT 7 row stays, marked K1")


func test_customers_content_8() -> void:
	var rows: Dictionary = {
		# id: [group min, group max, budget per person, patience minutes]
		"office": [1, 2, 1200, 12.0],
		"local": [1, 2, 900, 20.0],
		"family": [3, 4, 1000, 20.0],
	}
	for id: String in rows:
		var c: CustomerDef = db.customer(StringName(id))
		var expected: Array = rows[id]
		assert_eq([c.group_min, c.group_max, c.budget_per_person, c.patience_minutes], expected, id)
	var office: CustomerDef = db.customer(&"office")
	assert_eq([office.arrivals[0].start_minute, office.arrivals[0].end_minute], [11 * 60 + 30, 13 * 60 + 30])
	assert_eq([office.arrivals[1].start_minute, office.arrivals[1].end_minute], [18 * 60, 20 * 60])
	assert_eq([office.arrivals[0].strength, office.arrivals[1].strength], [&"strong", &"light"])
	assert_eq(office.arrivals[0].days, &"weekdays")
	assert_eq([office.affinity(&"modern"), office.affinity(&"neon_night"), office.affinity(&"kawaii")], [1, 1, 0])
	var local: CustomerDef = db.customer(&"local")
	assert_eq([local.arrivals[0].start_minute, local.arrivals[0].end_minute], [11 * 60, 14 * 60])
	assert_eq([local.arrivals[1].start_minute, local.arrivals[1].end_minute], [17 * 60, 19 * 60])
	assert_eq([local.affinity(&"seaside"), local.affinity(&"traditional")], [2, 1], "Seaside ++, Traditional +")
	var family: CustomerDef = db.customer(&"family")
	assert_eq(family.arrivals[0].days, &"weekends")
	assert_eq([family.arrivals[0].start_minute, family.arrivals[0].end_minute], [12 * 60, 14 * 60])
	assert_eq([family.arrivals[1].start_minute, family.arrivals[1].end_minute], [17 * 60, 20 * 60])
	assert_eq(family.seats, [&"table"] as Array[StringName])


func test_styles_content_9() -> void:
	var tolerance: Dictionary = {
		"traditional": 0.15, "seaside": 0.0, "modern": 0.10, "neon_night": 0.05, "kawaii": -0.05,
	}
	for id: String in tolerance:
		var expected: float = tolerance[id]
		assert_almost_eq(db.style(StringName(id)).price_tolerance, expected, 0.0001, id)


func test_supplier_content_11() -> void:
	var prices: Dictionary = {
		"rice": 12, "rice_vinegar": 8, "nori_sheet": 10, "egg": 10, "sugar": 4, "feed_pellet": 6,
		"salmon_portion": 90, "cucumber": 15,
	}
	assert_eq(db.all_supplier_offers().size(), prices.size())
	for id: String in prices:
		var expected: int = prices[id]
		assert_eq(db.supplier_price(StringName(id)), expected, id)
	assert_eq(db.supplier_price(&"salmon"), -1, "whole fish are not sold")
	assert_eq(db.balance().seed_price_per_tile, 5, "seeds 5 per tile")


func test_balance_content_1_3_6_8() -> void:
	var b: BalanceDef = db.balance()
	assert_eq(b.opening_hours.size(), 2)
	assert_eq([b.opening_hours[0].start_minute, b.opening_hours[0].end_minute], [11 * 60, 14 * 60 + 30])
	assert_eq([b.opening_hours[1].start_minute, b.opening_hours[1].end_minute], [17 * 60, 22 * 60])
	assert_true(b.is_open_at(12 * 60))
	assert_false(b.is_open_at(15 * 60))
	assert_eq(b.arrival_groups_per_hour, 6.0)
	assert_eq([b.freshness_hours_ambient, b.freshness_hours_cold, b.produce_decay_factor], [24.0, 96.0, 0.5])
	assert_eq([b.freshness_full_grade_min, b.freshness_raw_min], [70.0, 40.0])
	assert_eq([b.grade_multiplier(&"C"), b.grade_multiplier(&"B"), b.grade_multiplier(&"A"),
			b.grade_multiplier(&"S")], [0.8, 1.0, 1.15, 1.35])
	assert_eq([b.fertility_per_fertilizer, b.fertility_irrigation_per_day, b.fertility_low_threshold,
			b.fertility_low_yield], [25.0, 2.0, 30.0, 0.6])
	assert_eq([b.temp_tolerance, b.temp_tolerance_condition], [5.0, 0.4])


func test_item_decay_content_6() -> void:
	var decay: Dictionary = {}
	for it: ItemDef in db.all_items():
		decay[String(it.id)] = String(it.decay)
	assert_eq(decay, {
		"compost": "none", "cucumber": "produce", "egg": "produce", "feed_pellet": "none", "fish_scraps": "seafood",
		"nori_sheet": "none", "paddy_rice": "none", "rice": "none", "rice_bran": "none", "rice_vinegar": "none",
		"salmon": "seafood", "salmon_portion": "seafood", "salmon_roe": "seafood", "shari": "none",
		"shiso": "produce", "sugar": "none",
	})


func test_storage_content_6() -> void:
	var b: BalanceDef = db.balance()
	assert_eq(b.crate_units, 10, "a crate holds 10 units")
	assert_eq(b.spoiled_item, &"compost", "spoiled food becomes compost")
	assert_eq(b.freshness_hours_ambient, 24.0)
	assert_eq(b.freshness_hours_cold, 96.0)
	var rows: Dictionary = {
		"storage_shelf": [Vector2i(2, 1), &"ambient", 6, 300, 0],
		"cold_storage": [Vector2i(2, 2), &"cold", 16, 2500, 10],
		"fridge": [Vector2i(1, 1), &"cold", 4, 1200, 3],
	}
	for id: String in rows:
		var d: BuildingDef = db.building(StringName(id))
		var expected: Array = rows[id]
		assert_eq([d.size, d.storage, d.capacity, d.cost, d.running_cost_per_hour], expected, id)
	assert_eq(db.item(&"compost").decay, &"none")
