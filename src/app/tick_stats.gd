class_name TickStats
extends RefCounted
## Durations of the most recent sim ticks (or frames), in milliseconds, kept in a
## ring buffer of [member capacity] samples. Pure: the caller measures and feeds it.
## [codeblock]
## SimDriver.tick_stats.average_ms()        # F3 overlay
## SimDriver.tick_stats.percentile_ms(99.0) # p99 over the last [member capacity] ticks
## [/codeblock]
## [code]SimDriver[/code] records every tick it steps; the bench probe swaps in a
## bigger buffer so it keeps the whole measured run.

## Samples kept by default (60 real seconds of ticks at 1×).
const DEFAULT_CAPACITY: int = 600

## Most samples kept; older ones are overwritten.
var capacity: int = DEFAULT_CAPACITY
## Samples recorded since creation or [method clear], including overwritten ones.
var total_count: int = 0

var _samples: PackedFloat64Array = PackedFloat64Array()
var _next: int = 0


## A buffer keeping the last [param p_capacity] samples (at least 1).
func _init(p_capacity: int = DEFAULT_CAPACITY) -> void:
	capacity = maxi(p_capacity, 1)


## Records one duration given in microseconds.
func add_usec(usec: int) -> void:
	add_ms(usec / 1000.0)


## Records one duration in milliseconds.
func add_ms(ms: float) -> void:
	if _samples.size() < capacity:
		_samples.append(ms)
	else:
		_samples[_next] = ms
	_next = (_next + 1) % capacity
	total_count += 1


## Samples currently held (at most [member capacity]).
func count() -> int:
	return _samples.size()


## Forgets every sample.
func clear() -> void:
	_samples = PackedFloat64Array()
	_next = 0
	total_count = 0


## The held samples, oldest first.
func samples() -> PackedFloat64Array:
	if _samples.size() < capacity:
		return _samples.duplicate()
	var out: PackedFloat64Array = _samples.slice(_next)
	out.append_array(_samples.slice(0, _next))
	return out


## Mean of the held samples (0 when empty).
func average_ms() -> float:
	return average(_samples)


## The [param p]th percentile (0..100) of the held samples (0 when empty).
func percentile_ms(p: float) -> float:
	return percentile(_samples, p)


## Largest held sample (0 when empty).
func max_ms() -> float:
	var best: float = 0.0
	for v: float in _samples:
		best = maxf(best, v)
	return best


## Mean of [param values] (0 when empty).
static func average(values: PackedFloat64Array) -> float:
	if values.is_empty():
		return 0.0
	var sum: float = 0.0
	for v: float in values:
		sum += v
	return sum / values.size()


## Nearest-rank [param p]th percentile (0..100) of [param values]: the smallest
## value with at least p% of the samples at or below it. 0 when empty.
static func percentile(values: PackedFloat64Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: PackedFloat64Array = values.duplicate()
	sorted.sort()
	var rank: int = ceili(clampf(p, 0.0, 100.0) / 100.0 * sorted.size())
	return sorted[clampi(rank - 1, 0, sorted.size() - 1)]
