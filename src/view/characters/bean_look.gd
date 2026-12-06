class_name BeanLook
extends RefCounted
## Builds a dressed bean (ART §6): the base `char_bean` model plus hair and role
## accessories, recoloured per instance through the key swatches (skin,
## outfit, hair, accent) of the character toon shader. All colours are palette
## swatch names, so variation stays on the palette.
##
##     var chef: Node3D = BeanLook.build({"role": "chef", "hair": "short",
##             "skin": "skin_mid", "outfit": "noren_indigo", "hair_color": "ui_ink"})
##     chef.add_child(BeanAnimator.new())
##
## M1-07 extends this with seeded variation, more hair and hats, and held items.

## Role -> accessory models (ART §6 table). Missing models are skipped.
const ROLE_ACCESSORIES: Dictionary = {
	"chef": ["char_acc_hachimaki", "char_acc_apron"],
	"waiter": [],
	"farmhand": ["char_acc_straw_hat"],
	"fish_handler": ["char_acc_cap"],
	"owner": [],
	"customer": [],
}
## Hair style name -> model.
const HAIR_MODELS: Dictionary = {
	"short": "char_hair_short",
	"bun": "char_hair_bun",
	"spiky": "char_hair_spiky",
	"bob": "char_hair_bob",
	"none": "",
}
## Default swatches per key.
const DEFAULTS: Dictionary = {
	"role": "customer",
	"hair": "short",
	"skin": "skin_mid",
	"outfit": "roof_teal",
	"hair_color": "ui_ink",
	"accent": "paper",
}


## Builds a bean. `look` keys: role, hair, skin, outfit, hair_color, accent
## (swatch names; see DEFAULTS). The owner always wears the indigo coat colour.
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
	var hair_model: String = str(HAIR_MODELS.get(str(l["hair"]), ""))
	var hats: Array = ROLE_ACCESSORIES.get(role, [])
	# A hat replaces the hair cap underneath it.
	var wears_hat: bool = hats.has("char_acc_straw_hat") or hats.has("char_acc_cap")
	if hair_model != "" and not wears_hat:
		_attach(body, hair_model)
	for acc: Variant in hats:
		_attach(body, str(acc))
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


static func _attach(body: Node3D, model_name: String) -> void:
	if not ModelLibrary.exists(model_name):
		return
	var acc: Node3D = ModelLibrary.instantiate(model_name)
	body.add_child(acc)
