class_name TankState
extends RefCounted
## One container on a map (a placed [code]container[/code] building such as the
## round tank) as [LivestockSystem] sees it: its water, its feed hopper, its
## fish and its harvest output buffer.
##
## Read it through [method LivestockSystem.tank]; change it only through the
## system's methods or the livestock commands.

## Entity id of the placed structure.
var id: int = 0
## Map the tank stands on.
var map_id: StringName = &""
## Its building definition id ([code]&"round_tank"[/code]).
var def_id: StringName = &""
## The water in the tank.
var water: TankWater = TankWater.new()
## Feed units in the hopper (eaten continuously by the fish).
var feed: float = 0.0
## The fish, or null when the tank is empty.
var cohort: Cohort = null
## Harvested items waiting to be collected (whole fish), oldest first. Hauling
## (M1-06) and storage (M1-05) take from here through
## [method LivestockSystem.take_output].
var output: Array[ItemStack] = []

# Derived from the grid by WaterLink on every rescan. Not saved.
## True when a water source reaches the tank (see [WaterLink]).
var connected: bool = false
## Entity ids of the water sources reaching the tank, ascending.
var source_ids: Array[int] = []
## Water the sources deliver (meaningful only when [member connected]).
var source: TankWater = TankWater.new()


## True when fish live in the tank.
func is_stocked() -> bool:
	return cohort != null and cohort.count > 0


## Fish in the tank.
func fish_count() -> int:
	return cohort.count if cohort != null else 0


## Units of [param item] waiting in [member output] (any grade).
func output_count(item: StringName) -> int:
	var n: int = 0
	for stack: ItemStack in output:
		if stack.item == item:
			n += stack.qty
	return n


## Adds [param stack] to [member output], merging it into a matching stack.
func put_output(stack: ItemStack) -> void:
	if stack == null or stack.is_empty():
		return
	for existing: ItemStack in output:
		if existing.can_merge(stack):
			existing.qty += stack.qty
			return
	output.append(stack.duplicate_stack())


## The saved form (derived water-link fields are left out).
func to_dict() -> Dictionary:
	var out_list: Array = []
	for stack: ItemStack in output:
		out_list.append(stack.to_dict())
	var cohort_data: Variant = null
	if cohort != null:
		cohort_data = cohort.to_dict()
	return {
		"id": id, "map": String(map_id), "def": String(def_id),
		"water": water.to_dict(), "feed": ExactFloat.encode(feed),
		"cohort": cohort_data,
		"output": out_list,
	}


## Rebuilds a tank from [method to_dict].
static func from_dict(data: Dictionary) -> TankState:
	var t: TankState = TankState.new()
	t.id = DataRead.as_int(data.get("id"))
	t.map_id = DataRead.as_string_name(data.get("map"))
	t.def_id = DataRead.as_string_name(data.get("def"))
	t.water = TankWater.from_dict(DataRead.as_dict(data.get("water")))
	t.feed = ExactFloat.decode(data.get("feed"))
	var cohort_data: Variant = data.get("cohort")
	if cohort_data is Dictionary:
		var cd: Dictionary = cohort_data
		t.cohort = Cohort.from_dict(cd)
	for entry: Variant in DataRead.as_array(data.get("output")):
		t.output.append(ItemStack.from_dict(DataRead.as_dict(entry)))
	return t
