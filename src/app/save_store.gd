class_name SaveStore
extends RefCounted
## Save slots on disk (TECH §8). Each slot is a folder [code]<root>/<slot>/[/code]
## with the files listed in [SaveFormat]. [code]SaveManager[/code] (the autoload)
## uses it; tests use it directly with their own [member root].
##
## [b]Atomic writes.[/b] A save is written to [code]<slot>.tmp/[/code] and every
## file is read back and checked. Only then is it swapped in:
## [codeblock]
## <slot>     -> <slot>.old      (the previous save, moved aside)
## <slot>.tmp -> <slot>          (the commit point)
## delete <slot>.old
## [/codeblock]
## If the process dies at any step, [method recover] (run before every read and
## write of the slot) restores a consistent slot: an unfinished
## [code]<slot>.tmp[/code] is discarded; a lone [code]<slot>.old[/code] (killed
## between the two renames) is moved back, so the previous save comes back
## intact; a [code]<slot>.old[/code] next to a committed [code]<slot>[/code] is
## deleted. This covers a killed or crashed process. It doesn't cover a power
## cut: Godot can't flush files to the disk itself.
##
## [b]Compression.[/b] [code]world.json.gz[/code] is a standard gzip file
## ([method PackedByteArray.compress]), so any gzip tool opens it.
## [method FileAccess.open_compressed] writes Godot's own block format instead
## (it starts with "GCPF"), which only Godot reads; the reader accepts both.
##
## Errors never raise engine errors: functions return an [enum Error] and put a
## sentence for the player in [member last_error].

## Where the game keeps its saves.
const DEFAULT_ROOT: String = "user://saves"
## Names of the rotating autosave slots: autosave_1..autosave_[constant AUTOSAVE_COUNT].
const AUTOSAVE_PREFIX: String = "autosave_"
## Number of rotating autosave slots.
const AUTOSAVE_COUNT: int = 3
## Folder suffix of a save being written.
const STAGING_SUFFIX: String = ".tmp"
## Folder suffix of the previous save while the new one is swapped in.
const BACKUP_SUFFIX: String = ".old"
## Longest slot name.
const MAX_SLOT_NAME_LENGTH: int = 40
## Largest decompressed world document accepted (a guard against damaged files).
const MAX_WORLD_BYTES: int = 1 << 30
## Points where [member crash_at] can stop a save, in order: after the world
## file is staged; after every file is staged; after the previous save is moved
## aside; after the new save is in place but before the old copy is deleted.
const CRASH_POINTS: Array[StringName] = [&"writing", &"staged", &"swapping", &"swapped"]
## How often a rename is tried before giving up. Windows can briefly lock a new
## file (antivirus, search indexer), which makes a rename fail.
const RENAME_ATTEMPTS: int = 5
## Wait between rename attempts, in milliseconds.
const RENAME_RETRY_MSEC: int = 40

const _GODOT_COMPRESSED_MAGIC: String = "GCPF"

## Folder that holds the slot folders. Tests point it at a unique folder.
var root: String = DEFAULT_ROOT
## Brings older saves up to the current schema when they are read.
var migrator: SaveMigrator
## Test hook: when set to one of [constant CRASH_POINTS], [method write] stops
## there as if the process had been killed (nothing is cleaned up) and returns
## [constant FAILED]. Never set it in the game.
var crash_at: StringName = &""
## What went wrong in the last call that failed, for the player. "" after a success.
var last_error: String = ""


## A store over [param p_root]. Without [param p_migrator], uses
## [method SaveMigrator.create_default].
func _init(p_root: String = DEFAULT_ROOT, p_migrator: SaveMigrator = null) -> void:
	root = p_root
	migrator = p_migrator if p_migrator != null else SaveMigrator.create_default()


## True for names made of 1 to [constant MAX_SLOT_NAME_LENGTH] lowercase
## letters, digits, [code]_[/code] and [code]-[/code]. (No dots, so slot names
## never collide with the [code].tmp[/code] and [code].old[/code] folders.)
static func is_valid_slot_name(slot: String) -> bool:
	if slot.is_empty() or slot.length() > MAX_SLOT_NAME_LENGTH:
		return false
	for c: String in slot:
		var ok: bool = (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_" or c == "-"
		if not ok:
			return false
	return true


## The autosave slot names, in rotation order.
static func autosave_slots() -> Array[String]:
	var names: Array[String] = []
	for i: int in AUTOSAVE_COUNT:
		names.append("%s%d" % [AUTOSAVE_PREFIX, i + 1])
	return names


## True for names reserved for autosaves.
static func is_autosave_slot(slot: String) -> bool:
	return slot.begins_with(AUTOSAVE_PREFIX)


## The folder of [param slot].
func slot_dir(slot: String) -> String:
	return root.path_join(slot)


## True when [param slot] holds a world file.
func has_slot(slot: String) -> bool:
	if not is_valid_slot_name(slot):
		return false
	recover(slot)
	return FileAccess.file_exists(slot_dir(slot).path_join(SaveFormat.WORLD_FILE))


## Writes [param doc] to [param slot] atomically (see the class description),
## with [param meta] as [code]meta.json[/code] and, when given,
## [param thumbnail] as [code]thumb.png[/code]. The meta's
## [code]"slot"[/code] and [code]"thumbnail"[/code] entries are set here. A
## thumbnail that fails to write is left out; anything else that fails keeps
## the previous save and returns an error.
func write(slot: String, doc: SaveDocument, meta: Dictionary, thumbnail: Image = null) -> Error:
	last_error = ""
	if not is_valid_slot_name(slot):
		return _fail(ERR_INVALID_PARAMETER, "'%s' is not a valid save name" % slot)
	if not doc.is_ok():
		return _fail(ERR_INVALID_DATA, doc.error)
	var made: Error = DirAccess.make_dir_recursive_absolute(root)
	if made != OK and made != ERR_ALREADY_EXISTS:
		return _fail(ERR_CANT_CREATE, "can't create the save folder %s (%s)" % [root, error_string(made)])
	recover(slot)
	var live: String = slot_dir(slot)
	var stage: String = live + STAGING_SUFFIX
	var backup: String = live + BACKUP_SUFFIX
	made = DirAccess.make_dir_recursive_absolute(stage)
	if made != OK:
		return _fail(ERR_CANT_CREATE, "can't create %s (%s)" % [stage, error_string(made)])

	var world_bytes: PackedByteArray = doc.to_json().to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	var err: Error = _write_verified(stage.path_join(SaveFormat.WORLD_FILE), world_bytes)
	if err != OK:
		return _abort_stage(stage, err)
	if _crashes_at(&"writing"):
		return FAILED
	var meta_out: Dictionary = meta.duplicate(true)
	meta_out["slot"] = slot
	meta_out["thumbnail"] = null
	if thumbnail != null and not thumbnail.is_empty():
		if thumbnail.save_png(stage.path_join(SaveFormat.THUMB_FILE)) == OK:
			meta_out["thumbnail"] = SaveFormat.THUMB_FILE
		else:
			DirAccess.remove_absolute(stage.path_join(SaveFormat.THUMB_FILE))
	err = _write_verified(stage.path_join(SaveFormat.META_FILE),
			JSON.stringify(meta_out, "\t", false, true).to_utf8_buffer())
	if err != OK:
		return _abort_stage(stage, err)
	if _crashes_at(&"staged"):
		return FAILED

	if DirAccess.dir_exists_absolute(live):
		err = _rename(live, backup)
		if err != OK:
			_abort_stage(stage, err)
			return _fail(err, "can't replace the previous save in %s (%s)" % [live, error_string(err)])
	if _crashes_at(&"swapping"):
		return FAILED
	err = _rename(stage, live)
	if err != OK:
		if DirAccess.dir_exists_absolute(backup):
			_rename(backup, live)
		_abort_stage(stage, err)
		return _fail(err, "can't move the new save into place in %s (%s)" % [live, error_string(err)])
	if _crashes_at(&"swapped"):
		return FAILED
	remove_tree(backup)
	return OK


## Reads [param slot]'s world document and migrates it to the current schema.
## Check [method SaveDocument.is_ok]; on failure [member SaveDocument.error]
## (also copied to [member last_error]) says why.
func read_document(slot: String) -> SaveDocument:
	last_error = ""
	var doc: SaveDocument = _read_document(slot)
	last_error = doc.error
	return doc


## Reads [param slot] and builds its world (see [method SaveDocument.to_world]
## for [param factory]). Returns null on failure, with [member last_error] set.
func load_world(slot: String, factory: Callable = Callable()) -> SimWorld:
	var doc: SaveDocument = read_document(slot)
	if not doc.is_ok():
		return null
	var world: SimWorld = doc.to_world(factory)
	last_error = doc.error
	return world


## [param slot]'s [code]meta.json[/code], or an empty Dictionary when it is
## missing or unreadable.
func read_meta(slot: String) -> Dictionary:
	if not is_valid_slot_name(slot):
		return {}
	recover(slot)
	var path: String = slot_dir(slot).path_join(SaveFormat.META_FILE)
	if not FileAccess.file_exists(path):
		return {}
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return DataRead.as_dict(json.data)


## Every slot with a world file, newest first (ties: by name). Each entry is the
## slot's meta (empty if unreadable) plus [code]"slot"[/code] (the folder name)
## and [code]"thumbnail_path"[/code] ("" when there is none).
func list_slots() -> Array[Dictionary]:
	var names: Array[String] = []
	if DirAccess.dir_exists_absolute(root):
		for dir_name: String in DirAccess.get_directories_at(root):
			var base: String = dir_name.trim_suffix(STAGING_SUFFIX).trim_suffix(BACKUP_SUFFIX)
			if is_valid_slot_name(base) and not names.has(base):
				names.append(base)
	var entries: Array[Dictionary] = []
	for slot: String in names:
		if not has_slot(slot):
			continue
		var entry: Dictionary = read_meta(slot)
		entry["slot"] = slot
		var thumb: String = slot_dir(slot).path_join(SaveFormat.THUMB_FILE)
		entry["thumbnail_path"] = thumb if FileAccess.file_exists(thumb) else ""
		entries.append(entry)
	entries.sort_custom(_newer_first)
	return entries


## The newest slot, or "" when there are no saves.
func latest_slot() -> String:
	var entries: Array[Dictionary] = list_slots()
	return "" if entries.is_empty() else str(entries[0]["slot"])


## The autosave slot the next autosave goes to: the first one that is empty,
## otherwise the one saved longest ago.
func next_autosave_slot() -> String:
	var oldest: String = ""
	var oldest_time: float = INF
	for slot: String in autosave_slots():
		var meta: Dictionary = read_meta(slot)
		if not has_slot(slot) or meta.is_empty():
			return slot
		var saved_at: float = DataRead.as_float(meta.get("saved_at_utc"))
		if saved_at < oldest_time:
			oldest = slot
			oldest_time = saved_at
	return oldest


## Deletes [param slot] (and any leftovers of an interrupted save).
func delete_slot(slot: String) -> Error:
	last_error = ""
	if not is_valid_slot_name(slot):
		return _fail(ERR_INVALID_PARAMETER, "'%s' is not a valid save name" % slot)
	var live: String = slot_dir(slot)
	for path: String in [live + STAGING_SUFFIX, live + BACKUP_SUFFIX, live]:
		var err: Error = remove_tree(path)
		if err != OK:
			return _fail(err, "can't delete %s (%s)" % [path, error_string(err)])
	return OK


## Brings [param slot] back to a consistent state after an interrupted save
## (see the class description). Safe to call at any time; [method write],
## [method read_document], [method read_meta] and [method list_slots] call it.
func recover(slot: String) -> void:
	var live: String = slot_dir(slot)
	var backup: String = live + BACKUP_SUFFIX
	var stage: String = live + STAGING_SUFFIX
	if DirAccess.dir_exists_absolute(backup):
		if DirAccess.dir_exists_absolute(live):
			remove_tree(backup)    # the new save was committed; the old copy is not needed
		else:
			_rename(backup, live)  # killed between the renames: the previous save comes back
	if DirAccess.dir_exists_absolute(stage):
		remove_tree(stage)         # an unfinished save is never valid


## Deletes the file or folder [param path] with everything in it. Missing paths
## are fine. Refuses [code]res://[/code] paths and the bare [code]user://[/code].
static func remove_tree(path: String) -> Error:
	var clean: String = path.simplify_path()
	if clean.begins_with("res://") or clean == "user://" or clean.length() < 4:
		return ERR_INVALID_PARAMETER
	if FileAccess.file_exists(clean):
		return DirAccess.remove_absolute(clean)
	if not DirAccess.dir_exists_absolute(clean):
		return OK
	var dir: DirAccess = DirAccess.open(clean)
	if dir == null:
		return DirAccess.get_open_error()
	dir.include_hidden = true
	for file: String in dir.get_files():
		var err: Error = DirAccess.remove_absolute(clean.path_join(file))
		if err != OK:
			return err
	for sub: String in dir.get_directories():
		var err: Error = remove_tree(clean.path_join(sub))
		if err != OK:
			return err
	return DirAccess.remove_absolute(clean)


func _read_document(slot: String) -> SaveDocument:
	var doc: SaveDocument = SaveDocument.new()
	if not is_valid_slot_name(slot):
		doc.error = "'%s' is not a valid save name" % slot
		return doc
	recover(slot)
	var path: String = slot_dir(slot).path_join(SaveFormat.WORLD_FILE)
	if not FileAccess.file_exists(path):
		doc.error = "there is no save called '%s'" % slot
		return doc
	var text: String = _read_world_text(path)
	if not last_error.is_empty():
		doc.error = last_error
		return doc
	doc = SaveDocument.from_json(text)
	if doc.is_ok():
		migrator.migrate(doc)
	return doc


func _write_verified(path: String, bytes: PackedByteArray) -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		var open_err: Error = FileAccess.get_open_error()
		return _fail(open_err, "can't write %s (%s)" % [path, error_string(open_err)])
	var stored: bool = file.store_buffer(bytes)
	var err: Error = file.get_error()
	file.close()
	if not stored or (err != OK and err != ERR_FILE_EOF):
		return _fail(ERR_FILE_CANT_WRITE, "can't write %s (disk full?)" % path)
	if FileAccess.get_file_as_bytes(path) != bytes:
		return _fail(ERR_FILE_CORRUPT, "%s did not read back as written" % path)
	return OK


## The world document's text; sets [member last_error] on failure.
func _read_world_text(path: String) -> String:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.size() > 2 and bytes[0] == 0x1f and bytes[1] == 0x8b:
		var raw: PackedByteArray = bytes.decompress_dynamic(MAX_WORLD_BYTES, FileAccess.COMPRESSION_GZIP)
		if raw.is_empty():
			last_error = "the save file %s is damaged" % path
			return ""
		return raw.get_string_from_utf8()
	if bytes.slice(0, 4).get_string_from_ascii() == _GODOT_COMPRESSED_MAGIC:
		var file: FileAccess = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
		if file == null:
			last_error = "the save file %s is damaged" % path
			return ""
		var text: String = file.get_as_text()
		file.close()
		return text
	last_error = "the save file %s is not a compressed save" % path
	return ""


func _rename(from: String, to: String) -> Error:
	var err: Error = FAILED
	for attempt: int in RENAME_ATTEMPTS:
		if attempt > 0:
			OS.delay_msec(RENAME_RETRY_MSEC)
		err = DirAccess.rename_absolute(from, to)
		if err == OK:
			return OK
	return err


func _abort_stage(stage: String, err: Error) -> Error:
	remove_tree(stage)
	return err


func _crashes_at(point: StringName) -> bool:
	if crash_at != point:
		return false
	last_error = "simulated crash at '%s'" % point
	return true


func _fail(err: Error, message: String) -> Error:
	last_error = message
	return err


static func _newer_first(a: Dictionary, b: Dictionary) -> bool:
	var ta: float = DataRead.as_float(a.get("saved_at_utc"))
	var tb: float = DataRead.as_float(b.get("saved_at_utc"))
	if ta != tb:
		return ta > tb
	return str(a.get("slot")) < str(b.get("slot"))
