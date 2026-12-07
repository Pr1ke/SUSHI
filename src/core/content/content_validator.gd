class_name ContentValidator
extends RefCounted
## The checks that need every table loaded (TECH §9): references resolve, every
## recipe group and dish station has a machine, and every item is reachable.
## Per-field checks (required, types, ranges) and duplicate ids happen while
## reading, in [ContentEntryReader] and [ContentLoader].
##
## Reachability: an item is reachable when the supplier sells it, a species is
## harvested as it, a crop yields it, or a recipe whose inputs are all reachable
## makes it (repeated until nothing changes), or it is what spoiled food becomes
## ([member BalanceDef.spoiled_item]). Fry and seeds are always for sale
## (CONTENT §11), so species and crops count as sources.

var _db: ContentDB
var _errors: Array[ContentError] = []


## A validator for [param db].
func _init(db: ContentDB) -> void:
	_db = db


## Runs every cross-table check and returns the errors found, in a stable order.
func validate(refs: Array[ContentRef]) -> Array[ContentError]:
	_check_refs(refs)
	_check_groups()
	_check_reachability()
	_errors.append_array(MapContentChecks.check(_db))
	return _errors


func _check_refs(refs: Array[ContentRef]) -> void:
	for ref: ContentRef in refs:
		if not _db.has_def(ref.table, ref.target):
			_errors.append(ContentError.new(ref.file, ref.entry, ref.field,
					"unknown %s \"%s\"" % [ContentDB.noun_of(ref.table), ref.target]))


func _check_groups() -> void:
	for recipe: RecipeDef in _db.all_recipes():
		if not recipe.group.is_empty() and _db.machines_for_group(recipe.group).is_empty():
			_errors.append(ContentError.new("recipes.json", String(recipe.id), "group",
					"no machine has recipe_group \"%s\"" % recipe.group))
	for dish: DishDef in _db.all_dishes():
		if not dish.station.is_empty() and _db.machines_for_group(dish.station).is_empty():
			_errors.append(ContentError.new("dishes.json", String(dish.id), "station",
					"no machine has recipe_group \"%s\"" % dish.station))


func _check_reachability() -> void:
	var reachable: Dictionary[StringName, bool] = {}
	for offer: SupplierDef in _db.all_supplier_offers():
		reachable[offer.item] = true
	for species: SpeciesDef in _db.all_species():
		reachable[species.harvest_item] = true
	for crop: CropDef in _db.all_crops():
		reachable[crop.yield_item] = true
	# Spoiled food turns into this item (M1-05).
	if not _db.balance().spoiled_item.is_empty():
		reachable[_db.balance().spoiled_item] = true
	var changed: bool = true
	while changed:
		changed = false
		for recipe: RecipeDef in _db.all_recipes():
			if not _all_reachable(recipe.inputs, reachable):
				continue
			for amount: ItemAmount in recipe.outputs:
				if not reachable.has(amount.item):
					reachable[amount.item] = true
					changed = true
	for item: ItemDef in _db.all_items():
		if reachable.has(item.id):
			continue
		var makers: PackedStringArray = []
		for recipe: RecipeDef in _db.recipes_making(item.id):
			makers.append(String(recipe.id))
		var message: String = "unreachable: no species, crop, recipe or supplier offer provides it"
		if not makers.is_empty():
			message = "unreachable: only made by recipes with unreachable inputs (%s)" % ", ".join(makers)
		_errors.append(ContentError.new("items.json", String(item.id), "", message))


static func _all_reachable(amounts: Array[ItemAmount], reachable: Dictionary[StringName, bool]) -> bool:
	for amount: ItemAmount in amounts:
		if not reachable.has(amount.item):
			return false
	return true
