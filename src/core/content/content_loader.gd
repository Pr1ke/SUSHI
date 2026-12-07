class_name ContentLoader
extends RefCounted
## Turns the JSON texts of [code]data/[/code] into a [ContentDB]: parses each
## file, reads every entry into its definition class, rejects duplicate ids, then
## runs [ContentValidator] for the checks that need every table (references,
## recipe groups, reachability). Use it through [method ContentDB.load_all] or
## [method ContentDB.from_texts].
##
## This is the one place in [code]src/core/[/code] that reads files (TECH §2
## allows it for the content loader). It uses [FileAccess] and [JSON] only.

## Errors found so far, in file order.
var errors: Array[ContentError] = []
## References recorded while reading, resolved by the validator.
var refs: Array[ContentRef] = []
## Table id → (entry id → [ContentDef]), each sorted by id.
var tables: Dictionary[StringName, Dictionary] = {}
## The balance constants read from [code]balance.json[/code].
var balance: BalanceDef = BalanceDef.new()
## File name → parsed JSON (or the raw text when it didn't parse), for the fingerprint.
var parsed: Dictionary = {}


## The texts of every known content file in [param dir], keyed by file name.
## Files that don't exist are left out (the loader then reports them missing).
static func read_dir(dir: String) -> Dictionary[String, String]:
	var texts: Dictionary[String, String] = {}
	for spec: Array in ContentDB.TABLES:
		var file: String = spec[1]
		var path: String = dir.path_join(file)
		if FileAccess.file_exists(path):
			texts[file] = FileAccess.get_file_as_string(path)
	return texts


## Builds a database from [param texts] (file name → JSON text). Never returns
## null: problems are listed in [member ContentDB.errors].
static func build(texts: Dictionary[String, String]) -> ContentDB:
	var loader: ContentLoader = ContentLoader.new()
	for spec: Array in ContentDB.TABLES:
		var table: StringName = spec[0]
		var file: String = spec[1]
		loader._load_file(table, file, texts)
	var db: ContentDB = ContentDB.new(loader.tables, loader.balance)
	db.fingerprint = Canonical.to_text(loader.parsed).sha256_text().left(12)
	var all: Array[ContentError] = loader.errors
	all.append_array(ContentValidator.new(db).validate(loader.refs))
	db.errors = all
	return db


func _load_file(table: StringName, file: String, texts: Dictionary[String, String]) -> void:
	tables[table] = {}
	if not texts.has(file):
		_error(file, "", "file is missing")
		return
	var text: String = texts[file]
	parsed[file] = text
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		_error(file, "", "invalid JSON at line %d: %s" % [json.get_error_line() + 1, json.get_error_message()])
		return
	parsed[file] = json.data
	if not (json.data is Array):
		_error(file, "", "expected an array of objects, got %s" % ContentText.describe(json.data))
		return
	var entries: Array = json.data
	if table == &"balance":
		_load_balance(file, entries)
		return
	var by_id: Dictionary[StringName, ContentDef] = {}
	var first_index: Dictionary[StringName, int] = {}
	for i: int in entries.size():
		if not (entries[i] is Dictionary):
			_error(file, "entry #%d" % (i + 1), "expected an object, got %s" % ContentText.describe(entries[i]))
			continue
		var entry: Dictionary = entries[i]
		var r: ContentEntryReader = ContentEntryReader.for_entry(file, i, entry, errors, refs)
		var def: ContentDef = _read_def(table, r)
		r.finish()
		if r.id.is_empty():
			continue
		if first_index.has(r.id):
			_error(file, r.entry, "duplicate id (first defined at entry #%d)" % (first_index[r.id] + 1))
			continue
		first_index[r.id] = i
		by_id[r.id] = def
	tables[table] = _sorted_by_id(by_id)


func _load_balance(file: String, entries: Array) -> void:
	var seen: Dictionary[StringName, int] = {}
	for i: int in entries.size():
		if not (entries[i] is Dictionary):
			_error(file, "entry #%d" % (i + 1), "expected an object, got %s" % ContentText.describe(entries[i]))
			continue
		var entry: Dictionary = entries[i]
		var r: ContentEntryReader = ContentEntryReader.for_entry(file, i, entry, errors, refs)
		if r.id.is_empty():
			continue
		if seen.has(r.id):
			_error(file, r.entry, "duplicate id (first defined at entry #%d)" % (seen[r.id] + 1))
			continue
		seen[r.id] = i
		balance.read_section(r)
	for section: StringName in BalanceDef.SECTIONS:
		if not seen.has(section):
			_error(file, "", "missing section \"%s\"" % section)


func _read_def(table: StringName, r: ContentEntryReader) -> ContentDef:
	match table:
		&"items":
			return ItemDef.read(r)
		&"species":
			return SpeciesDef.read(r)
		&"crops":
			return CropDef.read(r)
		&"machines":
			return MachineDef.read(r)
		&"recipes":
			return RecipeDef.read(r)
		&"buildings":
			return BuildingDef.read(r)
		&"dishes":
			return DishDef.read(r)
		&"customers":
			return CustomerDef.read(r)
		&"styles":
			return StyleDef.read(r)
		&"decor":
			return DecorDef.read(r)
		&"research":
			return ResearchDef.read(r)
		&"supplier":
			return SupplierDef.read(r)
		&"maps":
			return MapDef.read(r)
		&"surfaces":
			return SurfaceDef.read(r)
	push_error("ContentLoader: no definition class for table '%s'" % table)
	return null


static func _sorted_by_id(by_id: Dictionary[StringName, ContentDef]) -> Dictionary:
	var names: Array[String] = []
	for key: StringName in by_id:
		names.append(String(key))
	names.sort()
	var out: Dictionary = {}
	for name: String in names:
		out[StringName(name)] = by_id[StringName(name)]
	return out


func _error(file: String, entry: String, message: String) -> void:
	errors.append(ContentError.new(file, entry, "", message))
