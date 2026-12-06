class_name PixelDetail
extends RefCounted
## Pixel-art texture detail for the toon materials (ART §4a).
##
## `assets/shaders/pixel_detail.gdshaderinc` draws the patterns; this class
## decides which palette swatch gets which pattern, packs that into the small
## `detail_map` texture the shader reads, and switches pixel mode on the shared
## materials (ToonMaterials):
##
##     PixelDetail.enable(true)    # a PixelViewport scene
##     PixelDetail.enable(false)   # smooth renders (icon baker, full-res shots)
##
## Patterns change the tone within a swatch (0 light .. 3 deep), so the result
## stays on palette. An "alt" swatch, when given, is used for soft world-space
## patches (lighter grass, darker dirt).

## Pattern kinds; the values match the PD_* constants in the shader.
enum Kind { NONE, GRASS, SAND, PATH, SOIL, STONE, WOOD, ROOF, LEAVES, CROP, FABRIC }

## Swatch ref ("name" for all four tones, "name:tone" for one) -> [kind, alt swatch].
## Later entries override earlier ones, so a tone rule follows its swatch rule.
const RULES: Array = [
	["grass_mid", Kind.GRASS, "grass_light"],
	["grass_light", Kind.GRASS, ""],
	["grass_dark", Kind.GRASS, ""],
	["sand_light", Kind.SAND, ""],
	["sand_dark", Kind.SAND, ""],
	["sand_light:2", Kind.PATH, "sand_dark"],
	["soil", Kind.SOIL, ""],
	["stone", Kind.STONE, ""],
	["wood_light", Kind.WOOD, ""],
	["wood_mid", Kind.WOOD, ""],
	["wood_dark", Kind.WOOD, ""],
	["roof_red", Kind.ROOF, ""],
	["roof_teal", Kind.ROOF, ""],
	["rice_young", Kind.CROP, ""],
	["rice_ripe", Kind.CROP, ""],
	["noren_indigo", Kind.FABRIC, ""],
]
## Default width of the dithered band and shadow edges (N.L units).
const DEFAULT_DITHER: float = 0.12

static var _map: ImageTexture = null


## Turns pixel detail and dithered toon bands on or off for every shared toon
## material. `dither` is the width of the Bayer-dithered band edges.
static func enable(on: bool, dither: float = DEFAULT_DITHER) -> void:
	ToonMaterials.set_toon_param(&"detail_map", detail_map())
	ToonMaterials.set_toon_param(&"pixel_detail", 1.0 if on else 0.0)
	ToonMaterials.set_toon_param(&"band_dither", dither if on else 0.0)
	# The water shaders switch to hard, dithered bands and one-pixel lines.
	for path: String in [ToonMaterials.WATER_SEA, ToonMaterials.WATER_TANK, ToonMaterials.WATER_PADDY]:
		(ToonMaterials.get_material(path) as ShaderMaterial).set_shader_parameter(&"pixel_detail", 1.0 if on else 0.0)


## The 64 × 16 rule texture: one texel per palette tone column
## (R = kind, G = alt swatch cell index or 255).
static func detail_map() -> ImageTexture:
	if _map == null:
		_map = ImageTexture.create_from_image(build_image())
	return _map


## Builds the rule image from RULES (exposed for tests).
static func build_image() -> Image:
	var img: Image = Image.create(64, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 1.0, 0.0, 1.0))
	for rule: Array in RULES:
		var parts: PackedStringArray = str(rule[0]).split(":")
		var c: Vector2i = Palette.cell_of(parts[0])
		if c.x < 0:
			push_error("PixelDetail: unknown swatch '%s'" % parts[0])
			continue
		var alt_index: int = 255
		var alt_name: String = str(rule[2])
		if alt_name != "":
			var a: Vector2i = Palette.cell_of(alt_name)
			if a.x >= 0:
				alt_index = a.x + a.y * 16
		var tones: Array[int] = [0, 1, 2, 3]
		if parts.size() == 2:
			tones = [int(parts[1])]
		var kind: int = rule[1]
		for t: int in tones:
			img.set_pixel(c.x * 4 + t, c.y, Color8(kind, alt_index, 0, 255))
	return img
