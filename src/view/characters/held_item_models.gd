class_name HeldItemModels
extends RefCounted
## Which model a bean carries for an item or dish id (ART §6 "carry"), and how.
## Dishes (ids in data/dishes.json, plus "plate") ride on a plate held out in
## front; everything else travels as a crate over the head.
##
## Until M1-05 builds a crate per item kind (ART §11: colour-coded labels),
## fish items use the salmon crate and the rest the rice crate.

## How an item is carried.
enum Carry { NONE, CRATE, PLATE }

## Scale of a crate carried over the head (the model is 0.5 m wide).
const CRATE_SCALE: float = 0.62
## Item id -> crate model, for items that don't use [constant DEFAULT_CRATE].
const CRATE_MODELS: Dictionary = {
	&"salmon": "item_crate_salmon",
	&"salmon_portion": "item_crate_salmon",
	&"salmon_roe": "item_crate_salmon",
	&"fish_scraps": "item_crate_salmon",
}
## The crate for any other item.
const DEFAULT_CRATE: String = "item_crate_rice"
## Dish id -> plate model; dishes without one use [constant DEFAULT_PLATE].
const PLATE_MODELS: Dictionary = {
	&"salmon_nigiri": "dish_salmon_nigiri",
}
## The plate for any other dish (and for "plate", an empty or used plate).
const DEFAULT_PLATE: String = "dish_salmon_nigiri"
## Activity -> tool model held in the right hand.
const TOOLS: Dictionary = {
	CharacterSnapshot.WORK_CHOP: "char_tool_knife",
	CharacterSnapshot.WORK_NET: "char_tool_net",
	CharacterSnapshot.WORK_STIR: "char_tool_paddle",
	CharacterSnapshot.WORK_PLANT: "char_tool_seedling",
}


## How [param item] is carried. [param content] tells dishes apart (null: the
## shared content).
static func carry_of(item: StringName, content: ContentDB = null) -> Carry:
	if item.is_empty():
		return Carry.NONE
	if item == &"plate" or PLATE_MODELS.has(item):
		return Carry.PLATE
	var db: ContentDB = content if content != null else ContentDB.shared()
	return Carry.PLATE if db.has_def(&"dishes", item) else Carry.CRATE


## The model name for [param item] carried as [param carry].
static func model_of(item: StringName, carry: Carry) -> String:
	match carry:
		Carry.CRATE:
			return str(CRATE_MODELS.get(item, DEFAULT_CRATE))
		Carry.PLATE:
			return str(PLATE_MODELS.get(item, DEFAULT_PLATE))
	return ""


## The tool model for [param activity], or "" when it uses none.
static func tool_of(activity: StringName) -> String:
	return str(TOOLS.get(activity, ""))


## Builds the carried model for [param item], positioned for the carry pose in
## the bean's `body` space, or null when nothing is carried.
static func build(item: StringName, carry: Carry) -> Node3D:
	var model: String = model_of(item, carry)
	if model.is_empty() or not ModelLibrary.exists(model):
		return null
	var node: Node3D = ModelLibrary.instantiate(model)
	if carry == Carry.CRATE:
		node.position = BeanAnimator.CARRY_CRATE_POS
		node.scale = Vector3.ONE * CRATE_SCALE
	else:
		node.position = BeanAnimator.CARRY_PLATE_POS
	return node
