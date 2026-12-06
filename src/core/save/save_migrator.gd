class_name SaveMigrator
extends RefCounted
## Brings a [SaveDocument] from its schema up to [member target_schema], one
## [SaveMigration] step at a time (TECH §8).
##
## [codeblock]
## var migrator: SaveMigrator = SaveMigrator.create_default()   # steps under MIGRATIONS_ROOT
## if not migrator.migrate(doc):
##     print(doc.error)                                          # e.g. "saved by a newer version"
## [/codeblock]
## Tests build their own: [code]SaveMigrator.new([DummyStep.new()], 2)[/code].

## Folder searched for migration steps by [method create_default].
const MIGRATIONS_ROOT: String = "res://src/core/save/migrations/"

## The schema documents are brought to.
var target_schema: int = SaveFormat.CURRENT_SCHEMA
## Problems found in the step list (duplicates, gaps, steps past the target).
## [method migrate] still uses the steps it has and fails only when a document
## needs a missing one; the save tests check the game's migrator has none.
var problems: Array[String] = []

var _steps: Dictionary[int, SaveMigration] = {}


## A migrator with [param steps] up to [param p_target_schema].
func _init(steps: Array[SaveMigration] = [], p_target_schema: int = SaveFormat.CURRENT_SCHEMA) -> void:
	target_schema = p_target_schema
	for step: SaveMigration in steps:
		var from: int = step.from_schema()
		if from < 1 or from >= target_schema:
			problems.append("migration '%s' starts at schema %d, outside 1..%d"
					% [step.describe(), from, target_schema - 1])
		elif _steps.has(from):
			problems.append("two migrations start at schema %d" % from)
		else:
			_steps[from] = step
	for from: int in range(1, target_schema):
		if not _steps.has(from):
			problems.append("no migration from schema %d to %d" % [from, from + 1])


## The game's migrator: every [SaveMigration] under [param root], up to
## [constant SaveFormat.CURRENT_SCHEMA].
static func create_default(root: String = MIGRATIONS_ROOT,
		p_target_schema: int = SaveFormat.CURRENT_SCHEMA) -> SaveMigrator:
	var steps: Array[SaveMigration] = []
	for script: GDScript in ScriptCatalog.subclasses_of(&"SaveMigration", root):
		var instance: Object = script.new()
		var step: SaveMigration = instance as SaveMigration
		if step != null:
			steps.append(step)
	return SaveMigrator.new(steps, p_target_schema)


## The number of registered steps.
func step_count() -> int:
	return _steps.size()


## True when every step from schema 1 to [member target_schema] is present.
func is_complete() -> bool:
	return problems.is_empty()


## Migrates [param doc] in place up to [member target_schema]. Returns false and
## sets [member SaveDocument.error] when it can't: the document is from a newer
## build, a step is missing, or a step reports a problem. A document already at
## the target is left alone.
func migrate(doc: SaveDocument) -> bool:
	if not doc.is_ok():
		return false
	var schema: int = doc.schema()
	if schema < 1:
		doc.error = "the save has no valid schema number"
		return false
	if schema > target_schema:
		doc.error = "the save was made by a newer version of the game (save schema %d, this version reads up to %d)" \
				% [schema, target_schema]
		return false
	while schema < target_schema:
		var step: SaveMigration = _steps.get(schema, null)
		if step == null:
			doc.error = "can't upgrade the save: no migration from schema %d to %d" % [schema, schema + 1]
			return false
		var reason: String = step.migrate(doc.data)
		if not reason.is_empty():
			doc.error = "can't upgrade the save from schema %d: %s" % [schema, reason]
			return false
		schema += 1
		doc.data[SaveDocument.SCHEMA_KEY] = schema
	return true
