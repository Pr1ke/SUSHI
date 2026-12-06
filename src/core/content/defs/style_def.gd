class_name StyleDef
extends ContentDef
## A restaurant style (CONTENT §9). File: [code]data/styles.json[/code].
## Which segments a style draws is not stored here: it is the inverse of
## [member CustomerDef.style_affinity].

## Display name (English).
var name: String = ""
## Price tolerance bonus: 0.15 means customers accept prices 15% higher.
var price_tolerance: float = 0.0
## The decor kit, as a short description (the decor items themselves are in
## [code]decor.json[/code]).
var decor_kit: String = ""
## The interior music mood, as a short description.
var music_mood: String = ""


## Reads an entry of [code]styles.json[/code].
static func read(r: ContentEntryReader) -> StyleDef:
	var def: StyleDef = StyleDef.new()
	def.id = r.id
	def.name = r.req_string("name")
	def.price_tolerance = r.req_float("price_tolerance", -1.0, 1.0)
	def.decor_kit = r.opt_string("decor_kit")
	def.music_mood = r.opt_string("music_mood")
	return def
