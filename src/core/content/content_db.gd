class_name ContentDB
extends RefCounted
## The game's content: typed, read-only definitions loaded from
## [code]data/*.json[/code] and validated (TECH §9, D12).
##
## [codeblock]
## var content: ContentDB = world.content            # set on every SimWorld
## var salmon: SpeciesDef = content.species(&"salmon")
## salmon.grow_days                                  # 3.0
## for dish: DishDef in content.all_dishes(): ...    # sorted by id
## content.balance().starting_coins                  # 20000
## content.supplier_price(&"rice")                   # 12
## [/codeblock]
## Lookups return null for unknown ids. Lists are sorted by id (as Strings).
##
## Content is not state: it is loaded once, shared by every world through
## [method shared], and never saved or hashed (see [member fingerprint] for
## diagnostics). Never modify a definition. Systems look definitions up through
## [code]world.content[/code] when they need them, so the debug hot reload (F5,
## [code]src/debug/content_debug.gd[/code]) applies new numbers to live entities.
##
## Loading never stops at the first problem: [member errors] lists all of them,
## with file, entry and field ([method error_lines] for display). The tests in
## [code]tests/data/[/code] keep the real data free of errors.

## Where the game's content lives.
const DATA_DIR: String = "res://data"
## [table id, file name, noun used in messages]. One table per file.
const TABLES: Array[Array] = [
	[&"items", "items.json", "item"],
	[&"species", "species.json", "species"],
	[&"crops", "crops.json", "crop"],
	[&"machines", "machines.json", "machine"],
	[&"recipes", "recipes.json", "recipe"],
	[&"buildings", "buildings.json", "building"],
	[&"dishes", "dishes.json", "dish"],
	[&"customers", "customers.json", "customer segment"],
	[&"styles", "styles.json", "style"],
	[&"decor", "decor.json", "decor item"],
	[&"research", "research.json", "research node"],
	[&"supplier", "supplier.json", "supplier offer"],
	[&"balance", "balance.json", "balance section"],
	[&"maps", "map.json", "map"],
	[&"surfaces", "surfaces.json", "floor or wall style"],
]

## Every problem found while loading. Empty when the content is valid. Read only.
var errors: Array[ContentError] = []
## A short hash of the loaded JSON (12 hex digits), for diagnostics such as
## telling which data a save or a bug report was made with. Not part of the state.
var fingerprint: String = ""

var _tables: Dictionary[StringName, Dictionary] = {}
var _balance: BalanceDef
var _machines_by_group: Dictionary[StringName, Array] = {}
var _recipes_by_group: Dictionary[StringName, Array] = {}

static var _shared: ContentDB = null


## A database over already-read tables (table id → (id → [ContentDef]), sorted
## by id). Built by [ContentLoader]; [code]ContentDB.new()[/code] is empty.
func _init(p_tables: Dictionary[StringName, Dictionary] = {}, p_balance: BalanceDef = null) -> void:
	_tables = p_tables
	_balance = p_balance if p_balance != null else BalanceDef.new()
	for m: MachineDef in all_machines():
		if not m.recipe_group.is_empty():
			_index(_machines_by_group, m.recipe_group, m)
	for r: RecipeDef in all_recipes():
		_index(_recipes_by_group, r.group, r)


# --- loading ------------------------------------------------------------------

## Loads and validates the files in [param dir]. Files in [param overlay_dir],
## when given, replace the same-named files of [param dir] (tests use this to
## break one file of a known-good set). Never returns null; check [method is_valid].
static func load_all(dir: String = DATA_DIR, overlay_dir: String = "") -> ContentDB:
	var texts: Dictionary[String, String] = ContentLoader.read_dir(dir)
	if not overlay_dir.is_empty():
		texts.merge(ContentLoader.read_dir(overlay_dir), true)
	return from_texts(texts)


## Loads and validates content given as file name → JSON text.
static func from_texts(texts: Dictionary[String, String]) -> ContentDB:
	return ContentLoader.build(texts)


## The content of [constant DATA_DIR], loaded on first use and shared by every
## world. Reports an error (once) when it doesn't validate.
static func shared() -> ContentDB:
	if _shared == null:
		_shared = load_all()
		if not _shared.is_valid():
			push_error("ContentDB: %d error(s) in %s:\n%s"
					% [_shared.errors.size(), DATA_DIR, "\n".join(_shared.error_lines())])
	return _shared


## Replaces the shared content (debug hot reload, tests). Worlds that already
## hold the old content keep it until their [code]content[/code] is set.
static func set_shared(db: ContentDB) -> void:
	_shared = db


## The noun for ids of [param table] in messages ("item", "customer segment").
static func noun_of(table: StringName) -> String:
	for spec: Array in TABLES:
		if spec[0] == table:
			return str(spec[2])
	return String(table)


## True when loading found no errors.
func is_valid() -> bool:
	return errors.is_empty()


## The errors as one line each ([method ContentError.to_text]).
func error_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	for e: ContentError in errors:
		lines.append(e.to_text())
	return lines


# --- generic access -------------------------------------------------------------

## The definition [param id] of [param table] (for example [code]&"items"[/code]), or null.
func def(table: StringName, id: StringName) -> ContentDef:
	var by_id: Dictionary = _tables.get(table, {})
	var found: ContentDef = by_id.get(id, null)
	return found


## True when [param table] has an entry [param id].
func has_def(table: StringName, id: StringName) -> bool:
	var by_id: Dictionary = _tables.get(table, {})
	return by_id.has(id)


## Every definition of [param table], sorted by id.
func defs(table: StringName) -> Array[ContentDef]:
	var out: Array[ContentDef] = []
	var by_id: Dictionary = _tables.get(table, {})
	for value: Variant in by_id.values():
		var d: ContentDef = value
		out.append(d)
	return out


## The ids of [param table], sorted.
func ids(table: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var by_id: Dictionary = _tables.get(table, {})
	for key: Variant in by_id:
		out.append(StringName(str(key)))
	return out


# --- typed access ----------------------------------------------------------------

## The item [param id], or null.
func item(id: StringName) -> ItemDef:
	return def(&"items", id) as ItemDef


## Every item, sorted by id.
func all_items() -> Array[ItemDef]:
	var out: Array[ItemDef] = []
	out.assign(defs(&"items"))
	return out


## The species [param id], or null.
func species(id: StringName) -> SpeciesDef:
	return def(&"species", id) as SpeciesDef


## Every species, sorted by id.
func all_species() -> Array[SpeciesDef]:
	var out: Array[SpeciesDef] = []
	out.assign(defs(&"species"))
	return out


## The crop [param id], or null.
func crop(id: StringName) -> CropDef:
	return def(&"crops", id) as CropDef


## Every crop, sorted by id.
func all_crops() -> Array[CropDef]:
	var out: Array[CropDef] = []
	out.assign(defs(&"crops"))
	return out


## The machine or station [param id], or null.
func machine(id: StringName) -> MachineDef:
	return def(&"machines", id) as MachineDef


## Every machine and station, sorted by id.
func all_machines() -> Array[MachineDef]:
	var out: Array[MachineDef] = []
	out.assign(defs(&"machines"))
	return out


## The recipe [param id], or null.
func recipe(id: StringName) -> RecipeDef:
	return def(&"recipes", id) as RecipeDef


## Every recipe, sorted by id.
func all_recipes() -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	out.assign(defs(&"recipes"))
	return out


## The building [param id], or null.
func building(id: StringName) -> BuildingDef:
	return def(&"buildings", id) as BuildingDef


## Every building, sorted by id.
func all_buildings() -> Array[BuildingDef]:
	var out: Array[BuildingDef] = []
	out.assign(defs(&"buildings"))
	return out


## The machine or building [param id] (ids are unique across both), or null.
func placeable(id: StringName) -> PlaceableDef:
	var found: PlaceableDef = machine(id)
	return found if found != null else building(id)


## The map [param id] of [code]map.json[/code], or null.
func map_def(id: StringName) -> MapDef:
	return def(&"maps", id) as MapDef


## Every map definition, sorted by id.
func all_map_defs() -> Array[MapDef]:
	var out: Array[MapDef] = []
	out.assign(defs(&"maps"))
	return out


## The floor or wall style [param id] of [code]surfaces.json[/code], or null.
func surface(id: StringName) -> SurfaceDef:
	return def(&"surfaces", id) as SurfaceDef


## Every floor and wall style, sorted by id.
func all_surfaces() -> Array[SurfaceDef]:
	var out: Array[SurfaceDef] = []
	out.assign(defs(&"surfaces"))
	return out


## The default style of [param kind] ([code]floor[/code] or [code]wall[/code]),
## or null.
func default_surface(kind: StringName) -> SurfaceDef:
	for s: SurfaceDef in all_surfaces():
		if s.kind == kind and s.is_default:
			return s
	return null


## The dish [param id], or null.
func dish(id: StringName) -> DishDef:
	return def(&"dishes", id) as DishDef


## Every dish, sorted by id.
func all_dishes() -> Array[DishDef]:
	var out: Array[DishDef] = []
	out.assign(defs(&"dishes"))
	return out


## The customer segment [param id], or null.
func customer(id: StringName) -> CustomerDef:
	return def(&"customers", id) as CustomerDef


## Every customer segment, sorted by id.
func all_customers() -> Array[CustomerDef]:
	var out: Array[CustomerDef] = []
	out.assign(defs(&"customers"))
	return out


## The style [param id], or null.
func style(id: StringName) -> StyleDef:
	return def(&"styles", id) as StyleDef


## Every style, sorted by id.
func all_styles() -> Array[StyleDef]:
	var out: Array[StyleDef] = []
	out.assign(defs(&"styles"))
	return out


## The decor item [param id], or null.
func decor(id: StringName) -> DecorDef:
	return def(&"decor", id) as DecorDef


## Every decor item, sorted by id.
func all_decor() -> Array[DecorDef]:
	var out: Array[DecorDef] = []
	out.assign(defs(&"decor"))
	return out


## The research node [param id], or null.
func research(id: StringName) -> ResearchDef:
	return def(&"research", id) as ResearchDef


## Every research node, sorted by id.
func all_research() -> Array[ResearchDef]:
	var out: Array[ResearchDef] = []
	out.assign(defs(&"research"))
	return out


## The supplier's offer for item [param item_id], or null when it isn't sold.
func supplier_offer(item_id: StringName) -> SupplierDef:
	return def(&"supplier", item_id) as SupplierDef


## Every supplier offer, sorted by item id.
func all_supplier_offers() -> Array[SupplierDef]:
	var out: Array[SupplierDef] = []
	out.assign(defs(&"supplier"))
	return out


## The supplier's price for one [param item_id], or -1 when it isn't sold.
func supplier_price(item_id: StringName) -> int:
	var offer: SupplierDef = supplier_offer(item_id)
	return offer.price if offer != null else -1


## The global tuning constants. Never null.
func balance() -> BalanceDef:
	return _balance


# --- derived lookups ------------------------------------------------------------

## Machines whose [member MachineDef.recipe_group] is [param group], sorted by id.
func machines_for_group(group: StringName) -> Array[MachineDef]:
	var out: Array[MachineDef] = []
	var found: Array = _machines_by_group.get(group, [])
	out.assign(found)
	return out


## Recipes of [param group], sorted by id.
func recipes_in_group(group: StringName) -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	var found: Array = _recipes_by_group.get(group, [])
	out.assign(found)
	return out


## Recipes that output [param item_id], sorted by id.
func recipes_making(item_id: StringName) -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	for r: RecipeDef in all_recipes():
		if r.output_qty(item_id) > 0:
			out.append(r)
	return out


## Recipes that consume [param item_id], sorted by id (for example the fillet
## recipe of a species: [code]recipes_using(species.harvest_item)[/code]).
func recipes_using(item_id: StringName) -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	for r: RecipeDef in all_recipes():
		if r.input_qty(item_id) > 0:
			out.append(r)
	return out


## Dishes made at [param station] (a recipe group), sorted by id.
func dishes_at_station(station: StringName) -> Array[DishDef]:
	var out: Array[DishDef] = []
	for d: DishDef in all_dishes():
		if d.station == station:
			out.append(d)
	return out


static func _index(index: Dictionary[StringName, Array], key: StringName, value: ContentDef) -> void:
	if not index.has(key):
		index[key] = []
	index[key].append(value)
