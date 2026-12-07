class_name BeanLook
extends RefCounted
## Builds a dressed bean (ART §6): the base `char_bean` model plus hair, role
## accessories, hats, glasses and bags, recoloured per instance through the key
## swatches (skin, outfit, hair, accent) of the character toon shader. All
## colours are palette swatch names, so variation stays on the palette.
##
##     var look: Dictionary = BeanLook.look_for(&"chef", 42)   # seeded variation
##     var chef: Node3D = BeanLook.build(look)
##     chef.add_child(BeanAnimator.new())
##
## A look is a Dictionary: role, hair, skin, outfit, hair_color, accent
## (swatch names) and extras (an Array of accessory model names: hats,
## glasses, bags). [method look_for] picks them from a seed with a local
## RandomNumberGenerator, so the same entity always looks the same (never the
## global random functions). Explicit keys passed to [method build] win.
##
## A dressed bean stays within the 1,500-triangle character budget (ART §5):
## optional extras that would push it over are left off.

## Triangle budget for a dressed bean (ART §5).
const TRIANGLE_BUDGET: int = 1500
## Role -> accessory models (ART §6 table, GDD §11 roles). Unknown roles dress
## as customers. Missing models are skipped.
const ROLE_ACCESSORIES: Dictionary = {
	"owner": ["char_acc_coat"],
	"farmhand": ["char_acc_straw_hat"],
	"fish_handler": ["char_acc_cap", "char_acc_boots"],
	"processor": ["char_acc_bandana", "char_acc_apron"],
	"porter": ["char_acc_backpack"],
	"mechanic": ["char_acc_cap"],
	"cook": ["char_acc_bandana", "char_acc_apron"],
	"chef": ["char_acc_hachimaki", "char_acc_apron"],
	"server": ["char_acc_vest"],
	"waiter": ["char_acc_vest"],
	"dishwasher": ["char_acc_apron"],
	"customer": [],
}
## Hats that cover the whole head, so no hair model goes under them.
const FULL_HATS: Array[String] = ["char_acc_straw_hat", "char_acc_cap", "char_acc_bandana",
		"char_acc_beanie", "char_acc_bucket_hat"]
## Hair style name -> model (10 shapes counting "none", ART §6).
const HAIR_MODELS: Dictionary = {
	"short": "char_hair_short",
	"bun": "char_hair_bun",
	"spiky": "char_hair_spiky",
	"bob": "char_hair_bob",
	"ponytail": "char_hair_ponytail",
	"twintails": "char_hair_twintails",
	"long": "char_hair_long",
	"curly": "char_hair_curly",
	"quiff": "char_hair_quiff",
	"buns": "char_hair_buns",
	"none": "",
}
## Hair styles in a fixed order (seeded picks index into it).
const HAIR_STYLES: Array[String] = ["short", "bun", "spiky", "bob", "ponytail", "twintails", "long",
		"curly", "quiff", "buns", "none"]
## Customer hats and hair accessories (with the cap and straw hat: 7 kinds).
const HATS: Array[String] = ["char_acc_beanie", "char_acc_bucket_hat", "char_acc_beret", "char_acc_bow",
		"char_acc_flower", "char_acc_cap", "char_acc_straw_hat"]
## Skin swatches.
const SKINS: Array[String] = ["skin_light", "skin_mid", "skin_tan", "skin_deep"]
## Hair colour swatches.
const HAIR_COLORS: Array[String] = ["ui_ink", "outline", "wood_dark", "wood_mid", "soil", "sand_dark",
		"stone", "nori"]
## Customer outfit swatches (cheerful, on palette).
const OUTFITS: Array[String] = ["roof_teal", "roof_red", "ui_accent", "ui_good", "ui_warn", "tamago",
		"sea_mid", "otoro_pink", "avocado", "wood_light", "hamachi_cream", "salmon", "shadow_tint", "steel"]
## Accent swatches (collar, hats, bags).
const ACCENTS: Array[String] = ["paper", "tamago", "roof_red", "sea_shallow", "otoro_pink", "ui_good",
		"noren_indigo", "roof_teal", "ui_warn"]
## Role -> outfit swatches staff pick from (uniform-ish colours per role).
const ROLE_OUTFITS: Dictionary = {
	"owner": ["noren_indigo"],
	"farmhand": ["grass_dark", "wood_mid", "avocado", "soil"],
	"fish_handler": ["sea_deep", "roof_teal", "steel_dark"],
	"processor": ["steel", "sea_mid"],
	"porter": ["wood_mid", "soil", "ui_warn"],
	"mechanic": ["ui_warn", "steel_dark"],
	"cook": ["paper"],
	"chef": ["paper"],
	"server": ["paper"],
	"waiter": ["paper"],
	"dishwasher": ["sea_shallow", "steel"],
}
## Role -> accent swatches (headbands, caps, aprons).
const ROLE_ACCENTS: Dictionary = {
	"owner": ["paper"],
	"fish_handler": ["roof_red", "tamago", "ui_accent"],
	"processor": ["paper", "sea_shallow"],
	"mechanic": ["roof_red", "noren_indigo"],
	"cook": ["roof_red", "noren_indigo", "roof_teal"],
	"chef": ["noren_indigo", "roof_red"],
	"dishwasher": ["paper", "ui_good"],
}
## Default swatches per key.
const DEFAULTS: Dictionary = {
	"role": "customer",
	"hair": "short",
	"skin": "skin_mid",
	"outfit": "roof_teal",
	"hair_color": "ui_ink",
	"accent": "paper",
	"extras": [],
}

static var _tri_cache: Dictionary = {}


## A seeded look for [param role]: the same role and seed always give the same
## look. Pass it to [method build].
static func look_for(role: StringName, look_seed: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(look_seed)
	var r: String = String(role)
	var l: Dictionary = {"role": r}
	l["skin"] = _pick(rng, SKINS)
	l["hair"] = _pick(rng, HAIR_STYLES)
	if r == "owner" and l["hair"] == "none":
		# The Owner is the player's face in the world: always some hair.
		l["hair"] = "short"
	l["hair_color"] = _pick(rng, HAIR_COLORS)
	var outfits: Array = ROLE_OUTFITS.get(r, OUTFITS)
	l["outfit"] = _pick(rng, outfits)
	var accents: Array = ROLE_ACCENTS.get(r, ACCENTS)
	l["accent"] = _pick(rng, accents)
	var extras: Array[String] = []
	if r == "customer" or not ROLE_ACCESSORIES.has(r):
		if rng.randf() < 0.45:
			extras.append(_pick(rng, HATS))
		if rng.randf() < 0.2:
			extras.append("char_acc_glasses")
		if rng.randf() < 0.3:
			extras.append("char_acc_bag")
	elif rng.randf() < 0.12:
		extras.append("char_acc_glasses")
	l["extras"] = extras
	return l


## Builds a bean. `look` keys: role, hair, skin, outfit, hair_color, accent
## (swatch names), extras (accessory model names); see DEFAULTS. The Owner always
## wears the indigo coat colour.
static func build(look: Dictionary) -> Node3D:
	var l: Dictionary = DEFAULTS.duplicate()
	l.merge(look, true)
	var role: String = str(l["role"])
	if role == "owner":
		l["outfit"] = "noren_indigo"
	var root: Node3D = ModelLibrary.instantiate("char_bean")
	root.name = "Bean_" + role
	var body: Node3D = ModelLibrary.find_part(root, "body")
	if body == null:
		return root
	var tris: int = model_triangles("char_bean")
	var role_acc: Array = ROLE_ACCESSORIES.get(role, [])
	var extras: Array = l["extras"]
	var wears_hat: bool = false
	for acc: Variant in role_acc + extras:
		if FULL_HATS.has(str(acc)):
			wears_hat = true
	for acc: Variant in role_acc:
		tris += _attach(body, str(acc))
	var hair_model: String = str(HAIR_MODELS.get(str(l["hair"]), ""))
	if hair_model != "" and not wears_hat:
		tris += _attach(body, hair_model)
	for acc: Variant in extras:
		var model: String = str(acc)
		if role_acc.has(model):
			continue
		if tris + model_triangles(model) > TRIANGLE_BUDGET:
			continue
		tris += _attach(body, model)
	root.set_meta(&"triangles", tris)
	apply_colors(root, l)
	return root


## Sets the key colours on every mesh of a bean (the shader's instance uniforms).
static func apply_colors(root: Node, look: Dictionary) -> void:
	var params: Dictionary = {
		&"key_skin": Palette.color(str(look.get("skin", DEFAULTS["skin"]))),
		&"key_outfit": Palette.color(str(look.get("outfit", DEFAULTS["outfit"]))),
		&"key_hair": Palette.color(str(look.get("hair_color", DEFAULTS["hair_color"]))),
		&"key_accent": Palette.color(str(look.get("accent", DEFAULTS["accent"]))),
	}
	for mi: MeshInstance3D in ModelLibrary.mesh_instances(root):
		for p: StringName in params.keys():
			mi.set_instance_shader_parameter(p, params[p])


## Triangles of a built bean (base + everything attached), from [method build].
static func triangles_of(bean: Node3D) -> int:
	return DataRead.as_int(bean.get_meta(&"triangles", 0))


## Triangle count of model [param model_name] (cached; 0 when it doesn't exist).
static func model_triangles(model_name: String) -> int:
	if _tri_cache.has(model_name):
		return DataRead.as_int(_tri_cache[model_name])
	var total: int = 0
	if ModelLibrary.exists(model_name):
		var node: Node3D = ModelLibrary.instantiate(model_name)
		for mi: MeshInstance3D in ModelLibrary.mesh_instances(node):
			total += _mesh_triangles(mi.mesh)
		node.free()
	_tri_cache[model_name] = total
	return total


static func _mesh_triangles(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	return int(float(mesh.get_faces().size()) / 3.0)


static func _pick(rng: RandomNumberGenerator, from: Array) -> String:
	return str(from[rng.randi_range(0, from.size() - 1)])


## Attaches a model to the body; returns its triangle count (0 when missing).
static func _attach(body: Node3D, model_name: String) -> int:
	if not ModelLibrary.exists(model_name):
		return 0
	var acc: Node3D = ModelLibrary.instantiate(model_name)
	body.add_child(acc)
	return model_triangles(model_name)
