class_name BubbleIcons
extends RefCounted
## The pixel-art atlas for bean bubbles and little effects (ART §6, §8), drawn
## in code from palette colours, so it stays on palette and needs no asset
## files. Each cell is [constant CELL] × [constant CELL] texels; the bubble
## shader draws one texel per internal pixel at px3, so the icons read as crisp
## pixel art next to the world.
##
## Cells: a thought bubble (a frame with two trailing dots) or a speech bubble
## (a frame with a pointed tail) around an icon, plus frameless effect sprites.
##
##     var tex: Texture2D = BubbleIcons.texture()
##     var cell: Vector2i = BubbleIcons.cell_for(&"dish", &"salmon_nigiri")

## Texels per cell edge.
const CELL: int = 16
## Cells per atlas row.
const COLUMNS: int = 8
## Atlas rows.
const ROWS: int = 2
## Effect sprite: a small heart that floats up (happy).
const FX_HEART: StringName = &"fx_heart"
## Effect sprite: a steam puff (impatient).
const FX_PUFF: StringName = &"fx_puff"
## Effect sprite: knife sparks (chop).
const FX_CHOP: StringName = &"fx_chop"
## Effect sprite: water droplets (net).
const FX_SPLASH: StringName = &"fx_splash"
## Effect sprite: soil specks (plant).
const FX_DIRT: StringName = &"fx_dirt"

## Icon pixel maps. Characters map to palette swatches through PIXEL_COLORS;
## "." is transparent. Each icon is centred in the bubble's inner area.
const ICONS: Dictionary = {
	&"clock": [
		"..ooooo..",
		".oPPPPPo.",
		"oPPPoPPPo",
		"oPPPoPPPo",
		"oPPPooPPo",
		"oPPPPPoPo",
		"oPPPPPPPo",
		".oPPPPPo.",
		"..ooooo..",
	],
	&"hearts": [
		".rr.rr....",
		"rRrrrrr...",
		"rrrrrrr...",
		".rrrrr.pp.",
		"..rrr.pppp",
		"...r..pppp",
		"......pppp",
		".......pp.",
	],
	&"alert": [
		"..www..",
		"..www..",
		"..www..",
		"..www..",
		"...w...",
		".......",
		"..www..",
		"..www..",
	],
	&"greet": [
		"....oo..",
		"....oPo.",
		"....o.Po",
		"....o...",
		".ooo....",
		"oooo....",
		"ooo.....",
	],
	&"salmon_nigiri": [
		"...ssss...",
		".sSsSSsss.",
		"sSsSSsSss.",
		"WWWWWWWWWW",
		"WWWWWWWWWW",
		".WWWWWWWW.",
	],
	&"kappa_maki": [
		".nnnnnnn.",
		"nWWWWWWWn",
		"nWWgggWWn",
		"nWWgGgWWn",
		"nWWgggWWn",
		"nWWWWWWWn",
		".nnnnnnn.",
	],
	&"tamago_nigiri": [
		".tttttttt.",
		"tTtttttttt",
		"tttnntttt.",
		"WWWnnWWWWW",
		"WWWWWWWWWW",
		".WWWWWWWW.",
	],
	&"dish": [
		"..ooooo..",
		".oPPPPPo.",
		"oPPsssPPo",
		"oPPsWsPPo",
		".oPPPPPo.",
		"..ooooo..",
	],
}
## Pixel map characters -> [swatch, tone].
const PIXEL_COLORS: Dictionary = {
	"o": ["outline", 1],
	"P": ["paper", 0],
	"r": ["roof_red", 1],
	"R": ["paper", 0],
	"p": ["otoro_pink", 1],
	"w": ["ui_warn", 2],
	"s": ["salmon", 1],
	"S": ["salmon", 0],
	"W": ["rice_white", 1],
	"n": ["nori", 1],
	"g": ["cucumber", 1],
	"G": ["cucumber", 0],
	"t": ["tamago", 1],
	"T": ["tamago", 0],
	"b": ["sea_mid", 1],
	"B": ["sea_foam", 0],
	"d": ["soil", 1],
	"D": ["sand_dark", 1],
}
## Frameless effect sprites.
const FX: Dictionary = {
	FX_HEART: [
		".rr.rr.",
		"rRrrrrr",
		"rrrrrrr",
		".rrrrr.",
		"..rrr..",
		"...r...",
	],
	FX_PUFF: [
		"..PPP...",
		".PPPPP..",
		"PPPPPPP.",
		"PPPPPPPP",
		".PPPPPP.",
		"..PP.PP.",
	],
	FX_CHOP: [
		"..P..",
		"P.P.P",
		".PPP.",
		"P.P.P",
		"..P..",
	],
	FX_SPLASH: [
		".b...b.",
		"bB..bB.",
		"bb..bb.",
		"...b...",
		"..bB...",
		"..bb...",
	],
	FX_DIRT: [
		".d...D.",
		"D.d.d..",
		".dDd..d",
		"ddddDd.",
	],
}
## Bubble kinds drawn as speech bubbles (pointed tail); the rest are thought
## bubbles (two trailing dots).
const SPEECH: Array[StringName] = [&"alert", &"greet"]
## Cell order in the atlas (row-major).
const ORDER: Array[StringName] = [&"clock", &"hearts", &"alert", &"greet", &"salmon_nigiri", &"kappa_maki",
		&"tamago_nigiri", &"dish", FX_HEART, FX_PUFF, FX_CHOP, FX_SPLASH, FX_DIRT]

static var _texture: ImageTexture = null
static var _image: Image = null


## The atlas texture (built on first use).
static func texture() -> Texture2D:
	if _texture == null:
		_texture = ImageTexture.create_from_image(image())
	return _texture


## The atlas image (built on first use).
static func image() -> Image:
	if _image == null:
		_image = _build()
	return _image


## The atlas cell for a bubble of [param kind] ([CharacterSnapshot] BUBBLE_
## constants or an FX_ name). A dish bubble shows [param item]'s icon when the
## atlas has one, else a generic plate.
static func cell_for(kind: StringName, item: StringName = &"") -> Vector2i:
	var key: StringName = kind
	if kind == CharacterSnapshot.BUBBLE_DISH:
		key = item if ICONS.has(item) else &"dish"
	var i: int = ORDER.find(key)
	if i < 0:
		i = ORDER.find(&"alert")
	return Vector2i(i % COLUMNS, floori(float(i) / COLUMNS))


## True when [param kind] is drawn (a known bubble kind or effect).
static func has_kind(kind: StringName) -> bool:
	return kind == CharacterSnapshot.BUBBLE_DISH or ORDER.has(kind)


static func _build() -> Image:
	var img: Image = Image.create_empty(CELL * COLUMNS, CELL * ROWS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i: int in ORDER.size():
		var key: StringName = ORDER[i]
		var origin: Vector2i = Vector2i((i % COLUMNS) * CELL, floori(float(i) / COLUMNS) * CELL)
		if FX.has(key):
			var fx: Array = FX[key]
			_blit(img, fx, origin + _centre(fx, Vector2i(CELL, CELL)))
		else:
			_frame(img, origin, SPEECH.has(key))
			var icon: Array = ICONS[key]
			_blit(img, icon, origin + Vector2i(1, 1) + _centre(icon, Vector2i(14, 11)))
	return img


## Draws the bubble frame: a 16 × 13 box with rounded corners, a 1 px plum
## outline and a paper fill, and a tail below it (a pointed one for speech,
## two dots for thought).
static func _frame(img: Image, o: Vector2i, speech: bool) -> void:
	var ink: Color = Palette.color("outline")
	var fill: Color = Palette.color("paper", 0)
	var w: int = 16
	var h: int = 13
	for y: int in h:
		for x: int in w:
			var edge_x: bool = x == 0 or x == w - 1
			var edge_y: bool = y == 0 or y == h - 1
			if edge_x and edge_y:
				continue
			var near_x: bool = x == 1 or x == w - 2
			var near_y: bool = y == 1 or y == h - 2
			var ink_here: bool = edge_x or edge_y or (near_x and near_y)
			img.set_pixel(o.x + x, o.y + y, ink if ink_here else fill)
	var tail_ink: Array[Vector2i] = []
	var tail_fill: Array[Vector2i] = []
	if speech:
		tail_ink = [Vector2i(4, 13), Vector2i(6, 13), Vector2i(4, 14), Vector2i(5, 14), Vector2i(4, 15)]
		tail_fill = [Vector2i(5, 12), Vector2i(6, 12), Vector2i(5, 13)]
	else:
		tail_ink = [Vector2i(6, 13), Vector2i(7, 13), Vector2i(6, 14), Vector2i(7, 14), Vector2i(4, 15)]
	for p: Vector2i in tail_ink:
		img.set_pixel(o.x + p.x, o.y + p.y, ink)
	for p: Vector2i in tail_fill:
		img.set_pixel(o.x + p.x, o.y + p.y, fill)


static func _centre(rows: Array, area: Vector2i) -> Vector2i:
	var w: int = 0
	for row: Variant in rows:
		w = maxi(w, str(row).length())
	return Vector2i(floori((area.x - w) / 2.0), floori((area.y - rows.size()) / 2.0))


static func _blit(img: Image, rows: Array, at: Vector2i) -> void:
	for y: int in rows.size():
		var row: String = str(rows[y])
		for x: int in row.length():
			var ch: String = row[x]
			if not PIXEL_COLORS.has(ch):
				continue
			var spec: Array = PIXEL_COLORS[ch]
			img.set_pixel(at.x + x, at.y + y, Palette.color(str(spec[0]), DataRead.as_int(spec[1])))
