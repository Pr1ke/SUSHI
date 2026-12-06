class_name SaveDocument
extends RefCounted
## The body of [code]world.json.gz[/code]: [method SimWorld.to_dict] with a
## [code]"schema"[/code] key added in front (TECH §8). Turns a world into JSON
## text and back. Pure: no files (see [code]src/app/save_store.gd[/code]).
##
## [codeblock]
## var text: String = SaveDocument.from_world(world).to_json()
## var doc: SaveDocument = SaveDocument.from_json(text)
## if doc.is_ok() and SaveMigrator.create_default().migrate(doc):
##     var loaded: SimWorld = doc.to_world()
## [/codeblock]
## Errors never raise engine errors: they are written to [member error] for the
## caller to report.
##
## The JSON keeps every dictionary's insertion order (keys are not sorted), so a
## system that iterates a saved Dictionary sees the same order after loading as
## before saving. Floats are written at full precision, so they come back
## bit-identical.

## Key holding the schema number.
const SCHEMA_KEY: String = "schema"

## The document: [code]{"schema": N, "seed": "...", "tick": ..., "systems": {...}, ...}[/code].
var data: Dictionary = {}
## Why the document can't be used, or "" when it can.
var error: String = ""


## Creates a document around [param p_data] (taken as is, not copied).
func _init(p_data: Dictionary = {}) -> void:
	data = p_data


## The document of [param world] at [constant SaveFormat.CURRENT_SCHEMA].
static func from_world(world: SimWorld) -> SaveDocument:
	var body: Dictionary = {SCHEMA_KEY: SaveFormat.CURRENT_SCHEMA}
	body.merge(world.to_dict())
	return SaveDocument.new(body)


## Parses [param text] (the output of [method to_json]). On failure the result
## has [member error] set and empty [member data].
static func from_json(text: String) -> SaveDocument:
	var doc: SaveDocument = SaveDocument.new()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		doc.error = "world data is not valid JSON (line %d: %s)" % [json.get_error_line(), json.get_error_message()]
		return doc
	var parsed: Variant = json.data
	if not parsed is Dictionary:
		doc.error = "world data is not a JSON object"
		return doc
	var body: Dictionary = parsed
	if read_schema(body) < 1:
		doc.error = "world data has no valid \"%s\" number" % SCHEMA_KEY
		return doc
	doc.data = body
	return doc


## The schema number in [param body], or 0 when it is missing or not a whole
## positive number.
static func read_schema(body: Dictionary) -> int:
	var value: Variant = body.get(SCHEMA_KEY)
	if typeof(value) == TYPE_FLOAT:
		var number: float = value
		if number != floorf(number):
			return 0
	elif typeof(value) != TYPE_INT:
		return 0
	return maxi(DataRead.as_int(value), 0)


## True when [member error] is empty.
func is_ok() -> bool:
	return error.is_empty()


## The document's schema number (0 when missing or invalid).
func schema() -> int:
	return read_schema(data)


## The world seed stored in the document.
func world_seed() -> int:
	return DataRead.as_int(data.get("seed", 0))


## The tick stored in the document.
func world_tick() -> int:
	return DataRead.as_int(data.get("tick", 0))


## Compact JSON: insertion order kept, floats at full precision.
func to_json() -> String:
	return JSON.stringify(data, "", false, true)


## Builds the world. Without [param factory] this is [method SimWorld.from_dict]
## (every system under [code]res://src/sim/[/code], then the saved state). With
## one, [code]factory.call(seed)[/code] must return a [SimWorld] that already has
## its systems; the saved state is loaded into it. Returns null and sets
## [member error] when the factory returns no world. Call only on a document at
## [constant SaveFormat.CURRENT_SCHEMA] (see [SaveMigrator]).
func to_world(factory: Callable = Callable()) -> SimWorld:
	if not factory.is_valid():
		return SimWorld.from_dict(data)
	var made: Variant = factory.call(world_seed())
	if not made is SimWorld:
		error = "the world factory returned no SimWorld"
		return null
	var world: SimWorld = made
	world.load_dict(data)
	return world
