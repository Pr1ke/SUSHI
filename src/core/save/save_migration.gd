@abstract
class_name SaveMigration
extends RefCounted
## One schema bump of the save format: rewrites a world document from schema
## [method from_schema] to [code]from_schema() + 1[/code] (TECH §8).
##
## To change the save format:
## [br]1. Bump [constant SaveFormat.CURRENT_SCHEMA] (say to 2).
## [br]2. Add [code]src/core/save/migrations/m0002.gd[/code] (named after the
## schema it produces):
## [codeblock]
## class_name SaveMigrationM0002
## extends SaveMigration
##
## func from_schema() -> int:
##     return 1
##
## func describe() -> String:
##     return "crops: 'water' renamed to 'moisture'"
##
## func migrate(data: Dictionary) -> String:
##     var crops: Dictionary = DataRead.as_dict(DataRead.as_dict(data.get("systems")).get("crops"))
##     if crops.has("water"):
##         crops["moisture"] = crops["water"]
##         crops.erase("water")
##     return ""
## [/codeblock]
## [br]3. Save a fixture from the old build under
## [code]tests/fixtures/saves/schema_<old>/[/code] before the change, so the
## save tests keep loading it.
##
## [SaveMigrator.create_default] finds the class by itself (no list to edit).
## [code]_init()[/code] must take no arguments. A step only reads and writes
## plain JSON data: numbers may be floats, 64-bit values are decimal strings.
## The migrator sets [code]data["schema"][/code] after the step; the step
## doesn't have to.


## The schema this step reads. It produces [code]from_schema() + 1[/code].
@abstract func from_schema() -> int


## Rewrites [param data], a schema [method from_schema] document, in place.
## Return a reason (shown to the player) when the document can't be migrated,
## or "" on success.
@abstract func migrate(data: Dictionary) -> String


## One line for logs: what this step changes.
func describe() -> String:
	return "schema %d -> %d" % [from_schema(), from_schema() + 1]
