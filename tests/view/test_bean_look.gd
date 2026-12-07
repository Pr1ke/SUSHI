extends GutTest
## M1-07: seeded bean looks (palette, hair, hats, role accessories) are
## deterministic per entity, stay on the palette and within the triangle budget.


func test_the_same_seed_gives_the_same_look() -> void:
	for seed_value: int in [1, 2, 77, 123456]:
		assert_eq(BeanLook.look_for(&"customer", seed_value), BeanLook.look_for(&"customer", seed_value))


func test_different_seeds_vary_the_look() -> void:
	var looks: Dictionary = {}
	for seed_value: int in range(1, 41):
		looks[str(BeanLook.look_for(&"customer", seed_value))] = true
	assert_gt(looks.size(), 30, "40 customers look (almost) all different")
	var hair: Dictionary = {}
	for seed_value: int in range(1, 200):
		hair[BeanLook.look_for(&"customer", seed_value)["hair"]] = true
	assert_eq(hair.size(), BeanLook.HAIR_STYLES.size(), "every hair style shows up")


func test_every_swatch_is_on_the_palette() -> void:
	for role: StringName in CharacterSnapshot.ROLES:
		for seed_value: int in range(1, 30):
			var l: Dictionary = BeanLook.look_for(role, seed_value)
			for key: String in ["skin", "outfit", "hair_color", "accent"]:
				assert_true(Palette.has(str(l[key])), "%s %s = %s" % [role, key, l[key]])


func test_the_owner_wears_the_indigo_coat() -> void:
	var boss: Node3D = BeanLook.build(BeanLook.look_for(&"owner", 5))
	assert_not_null(boss.find_child("char_acc_coat", true, false), "coat model attached")
	assert_eq(str(BeanLook.look_for(&"owner", 5)["outfit"]), "noren_indigo")
	boss.free()


func test_role_accessories_are_attached() -> void:
	var expect: Dictionary = {
		&"chef": ["char_acc_hachimaki", "char_acc_apron"],
		&"farmhand": ["char_acc_straw_hat"],
		&"fish_handler": ["char_acc_cap", "char_acc_boots"],
		&"server": ["char_acc_vest"],
		&"porter": ["char_acc_backpack"],
		&"cook": ["char_acc_bandana", "char_acc_apron"],
	}
	for role: StringName in expect:
		var bean: Node3D = BeanLook.build(BeanLook.look_for(role, 9))
		for model: Variant in expect[role]:
			assert_not_null(bean.find_child(str(model), true, false), "%s wears %s" % [role, model])
		bean.free()


func test_a_full_hat_replaces_the_hair() -> void:
	var bean: Node3D = BeanLook.build({"role": "farmhand", "hair": "long"})
	assert_null(bean.find_child("char_hair_long", true, false), "no hair under the straw hat")
	bean.free()
	var bare: Node3D = BeanLook.build({"role": "customer", "hair": "long"})
	assert_not_null(bare.find_child("char_hair_long", true, false))
	bare.free()


func test_dressed_beans_stay_within_the_character_budget() -> void:
	var worst: int = 0
	for role: StringName in CharacterSnapshot.ROLES:
		for seed_value: int in range(1, 40):
			var bean: Node3D = BeanLook.build(BeanLook.look_for(role, seed_value))
			worst = maxi(worst, BeanLook.triangles_of(bean))
			bean.free()
	# The heaviest possible customer asks for everything; extras are dropped.
	var greedy: Node3D = BeanLook.build({"role": "chef", "hair": "curly",
			"extras": ["char_acc_glasses", "char_acc_bag", "char_acc_flower", "char_acc_beret"]})
	worst = maxi(worst, BeanLook.triangles_of(greedy))
	greedy.free()
	assert_lte(worst, BeanLook.TRIANGLE_BUDGET, "ART 5: characters <= 1,500 triangles")
	assert_gt(worst, 1000, "the count is real")
