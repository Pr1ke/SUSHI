extends GutTest
## M1-07: the bubble atlas has a cell for every bubble kind and the M1 dishes,
## drawn only in palette colours.


func test_every_kind_has_its_own_cell() -> void:
	var cells: Dictionary = {}
	for kind: StringName in [CharacterSnapshot.BUBBLE_CLOCK, CharacterSnapshot.BUBBLE_HEARTS,
			CharacterSnapshot.BUBBLE_ALERT, CharacterSnapshot.BUBBLE_GREET, BubbleIcons.FX_HEART, BubbleIcons.FX_PUFF]:
		assert_true(BubbleIcons.has_kind(kind), String(kind))
		cells[BubbleIcons.cell_for(kind)] = true
	for dish: StringName in [&"salmon_nigiri", &"kappa_maki", &"tamago_nigiri"]:   # tamago icon stays (K1)
		cells[BubbleIcons.cell_for(CharacterSnapshot.BUBBLE_DISH, dish)] = true
	assert_eq(cells.size(), 9, "nine different cells")
	assert_eq(BubbleIcons.cell_for(CharacterSnapshot.BUBBLE_DISH, &"no_such_dish"),
			BubbleIcons.cell_for(CharacterSnapshot.BUBBLE_DISH, &"dish"), "unknown dishes get the generic plate")


func test_m1_dishes_all_have_icons() -> void:
	for dish: DishDef in ContentDB.shared().all_dishes():
		assert_true(BubbleIcons.ICONS.has(StringName(dish.id)), "icon for %s" % dish.id)


func test_atlas_uses_only_palette_colours() -> void:
	var img: Image = BubbleIcons.image()
	assert_eq(img.get_size(), Vector2i(BubbleIcons.CELL * BubbleIcons.COLUMNS, BubbleIcons.CELL * BubbleIcons.ROWS))
	var allowed: Dictionary = {}
	for spec: Variant in BubbleIcons.PIXEL_COLORS.values():
		var a: Array = spec
		allowed[Palette.color(str(a[0]), DataRead.as_int(a[1])).to_html(false)] = true
	allowed[Palette.color("outline").to_html(false)] = true
	allowed[Palette.color("paper", 0).to_html(false)] = true
	var opaque: int = 0
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			opaque += 1
			assert_true(allowed.has(c.to_html(false)), "pixel (%d, %d) %s is on the palette" % [x, y, c.to_html(false)])
			if not allowed.has(c.to_html(false)):
				return
	assert_gt(opaque, 500, "the atlas is drawn")
