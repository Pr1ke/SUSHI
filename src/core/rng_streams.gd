class_name RngStreams
extends RefCounted
## Named random number streams, each seeded from the world seed plus the stream
## name (TECH §3.7). Use them through [method SimWorld.rng]:
## [codeblock]
## var rng: RandomNumberGenerator = world.rng(&"customers")
## var groups: int = rng.randi_range(0, 3)
## [/codeblock]
## Give each system (or purpose) its own stream, so adding a draw in one system
## doesn't shift the numbers another system sees. A stream is created on first
## use; its position ([member RandomNumberGenerator.state]) is saved.

var _world_seed: int = 0
var _streams: Dictionary[StringName, RandomNumberGenerator] = {}


## Creates the stream set for [param world_seed].
func _init(world_seed: int = 0) -> void:
	_world_seed = world_seed


## The generator of [param stream], created on first use.
func get_stream(stream: StringName) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = _streams.get(stream, null)
	if rng == null:
		assert(not stream.is_empty(), "RngStreams: stream name must not be empty")
		rng = RandomNumberGenerator.new()
		rng.seed = derive_seed(_world_seed, stream)
		_streams[stream] = rng
	return rng


## Names of the streams created so far, sorted.
func stream_names() -> Array[StringName]:
	var names: Array[String] = []
	for stream: StringName in _streams:
		names.append(String(stream))
	names.sort()
	var result: Array[StringName] = []
	for name: String in names:
		result.append(StringName(name))
	return result


## The seed of [param stream] for [param world_seed]: 64 bits of
## SHA-256("<seed>/<stream>"), stable across runs and machines.
static func derive_seed(world_seed: int, stream: StringName) -> int:
	return ("%d/%s" % [world_seed, stream]).sha256_buffer().decode_s64(0)


## Serializes each stream's position. 64-bit states are written as decimal
## strings, because JSON numbers lose precision above 2^53.
func to_dict() -> Dictionary:
	var states: Dictionary = {}
	for stream: StringName in stream_names():
		states[String(stream)] = str(_streams[stream].state)
	return states


## Restores the streams written by [method to_dict].
static func from_dict(world_seed: int, data: Dictionary) -> RngStreams:
	var streams: RngStreams = RngStreams.new(world_seed)
	for key: Variant in data:
		var rng: RandomNumberGenerator = streams.get_stream(StringName(str(key)))
		rng.state = DataRead.as_int(data[key])
	return streams
