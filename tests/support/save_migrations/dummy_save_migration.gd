class_name DummySaveMigration
extends SaveMigration
## Test-only migration (M0-04): schema 1 -> 2 of a pretend save history in
## which schema 2 renamed [CounterSystem]'s [code]"count"[/code] to
## [code]"value"[/code]. The fixture [code]tests/fixtures/saves/schema_1/[/code]
## still uses [code]"count"[/code], so a loaded counter only has its value when
## this step ran. It lives under tests/ so the game's migrator never sees it.


## See [method SaveMigration.from_schema].
func from_schema() -> int:
	return 1


## See [method SaveMigration.describe].
func describe() -> String:
	return "counter: 'count' renamed to 'value'"


## See [method SaveMigration.migrate].
func migrate(data: Dictionary) -> String:
	var systems: Dictionary = DataRead.as_dict(data.get("systems"))
	if not systems.has("counter"):
		return "the save has no counter system"
	var counter: Dictionary = DataRead.as_dict(systems["counter"])
	if counter.has("count"):
		counter["value"] = counter["count"]
		counter.erase("count")
	return ""
