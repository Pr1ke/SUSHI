class_name SaveFormat
extends RefCounted
## The save format (TECH §8): the current schema, the files of a save slot and
## the shape of [code]meta.json[/code]. Pure data rules; the file work is in
## [code]src/app/save_store.gd[/code].
##
## A slot is a folder [code]<root>/<slot>/[/code] holding:
## [codeblock]
## world.json.gz   gzip of the world document (SaveDocument): {"schema": N, ...SimWorld.to_dict()}
## meta.json       small, uncompressed: what a load menu shows without decompressing the world
## thumb.png       optional screenshot (skipped when there is no viewport, e.g. headless)
## [/codeblock]
## Bump [constant CURRENT_SCHEMA] whenever the world document changes shape in
## a way old saves must be rewritten for, and add the matching step under
## [code]src/core/save/migrations/[/code] (see [SaveMigration]).

## Schema written by this build. Saves from older schemas are migrated step by
## step on load ([SaveMigrator]); newer ones are refused.
const CURRENT_SCHEMA: int = 1
## The world document, gzip-compressed JSON.
const WORLD_FILE: String = "world.json.gz"
## Metadata for menus and offline catch-up, plain JSON.
const META_FILE: String = "meta.json"
## Optional thumbnail.
const THUMB_FILE: String = "thumb.png"


## The [code]meta.json[/code] content of a save of [param world].
## [param saved_at_utc]: Unix time in seconds (the app layer reads the clock;
## offline catch-up compares it with "now", TECH §7). [param playtime_sec]: real
## seconds played on this world so far. [param reason]: why it was saved
## ("manual", "interval", "focus_lost"...). [param game_version]:
## [code]application/config/version[/code]. Coins and stars stay null until the
## economy and reputation systems exist. The save store fills in
## [code]"thumbnail"[/code] ("thumb.png" or null) when it writes the slot.
static func build_meta(world: SimWorld, slot: String, reason: String, saved_at_utc: float,
		playtime_sec: float, game_version: String) -> Dictionary:
	return {
		"schema": CURRENT_SCHEMA,
		"game_version": game_version,
		"slot": slot,
		"reason": reason,
		"saved_at_utc": saved_at_utc,
		"playtime_sec": playtime_sec,
		"tick": world.tick,
		"day": world.clock.day(),
		"time": world.clock.time_string(),
		"coins": null,
		"stars": null,
		"thumbnail": null,
	}
