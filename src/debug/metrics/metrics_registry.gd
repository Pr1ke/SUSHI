class_name MetricsRegistry
extends RefCounted
## The metric sources a balance run samples ([MetricSource]).
## [codeblock]
## var reg: MetricsRegistry = MetricsRegistry.shared()   # every source under res://src/
## reg.columns()            # ["tick", "day", "hour", "coins", ...]
## reg.sample(world)        # one value per column
## [/codeblock]
## Tests build their own with [method MetricsRegistry.new] and [method register].

## Folder searched for sources by [method shared].
const SOURCES_ROOT: String = "res://src/"

static var _shared: MetricsRegistry = null

var _sources: Array[MetricSource] = []
var _columns: PackedStringArray = PackedStringArray()


## Every non-abstract [MetricSource] subclass under [constant SOURCES_ROOT].
static func shared() -> MetricsRegistry:
	if _shared == null:
		_shared = MetricsRegistry.new()
		for script: GDScript in ScriptCatalog.subclasses_of(&"MetricSource", SOURCES_ROOT):
			var instance: Object = script.new()
			_shared.register(instance as MetricSource)
	return _shared


## Adds [param source] in its [method MetricSource.order] position. Returns false
## (and reports an error) when it is null, its id is taken, or one of its
## columns is already used by another source.
func register(source: MetricSource) -> bool:
	if source == null:
		push_error("MetricsRegistry.register: not a MetricSource")
		return false
	for other: MetricSource in _sources:
		if other.source_id() == source.source_id():
			push_error("MetricsRegistry.register: source id '%s' is already registered" % source.source_id())
			return false
	for column: String in source.columns():
		if _columns.has(column):
			push_error("MetricsRegistry.register: column '%s' of source '%s' is already used"
					% [column, source.source_id()])
			return false
	var index: int = _sources.size()
	for i: int in _sources.size():
		if _runs_before(source, _sources[i]):
			index = i
			break
	_sources.insert(index, source)
	_rebuild_columns()
	return true


## The registered sources, in column order.
func sources() -> Array[MetricSource]:
	return _sources.duplicate()


## Every column name, in order.
func columns() -> PackedStringArray:
	return _columns.duplicate()


## One value per column of [method columns] for [param world]. A source that
## returns the wrong number of values gets its columns padded with 0 or cut,
## and an error is reported.
func sample(world: SimWorld) -> Array:
	var out: Array = []
	for source: MetricSource in _sources:
		var values: Array = source.sample(world)
		var want: int = source.columns().size()
		if values.size() != want:
			push_error("MetricsRegistry: source '%s' returned %d values for %d columns"
					% [source.source_id(), values.size(), want])
			values = values.duplicate()
			values.resize(want)
			for i: int in want:
				if values[i] == null:
					values[i] = 0
		out.append_array(values)
	return out


func _rebuild_columns() -> void:
	_columns = PackedStringArray()
	for source: MetricSource in _sources:
		_columns.append_array(source.columns())


static func _runs_before(a: MetricSource, b: MetricSource) -> bool:
	if a.order() != b.order():
		return a.order() < b.order()
	return String(a.source_id()) < String(b.source_id())
