class_name JobBoard
extends RefCounted
## The pending jobs of the whole world (M1-06, design M1-06 §3), owned by
## [JobBoard]. Dedupes by [method Job.key], gives each job to at most
## one staff member, picks the best job for one, and saves.

## All jobs, by ascending id.
var _jobs: Dictionary[int, Job] = {}
## The id the next posted job gets.
var _next_id: int = 1
## Dedupe key → the first tick the key may be posted again (set by
## [method mark_unreachable]; clicked jobs are never cooled down).
var _cooldown: Dictionary[String, int] = {}


## Posts [param p_job] at tick [param now_tick] and returns its id. An open job
## with the same key ([method Job.key]) is not posted again: a clicked job
## promotes it to `owner_only`, anything else returns its id unchanged. A
## non-clicked repost during its cooldown ([method mark_unreachable]) returns 0.
func post(p_job: Job, now_tick: int) -> int:
	var key: String = p_job.key()
	var expired: Array[String] = []
	for cooldown_key: String in _cooldown:
		if _cooldown[cooldown_key] <= now_tick:
			expired.append(cooldown_key)
	for cooldown_key: String in expired:
		_cooldown.erase(cooldown_key)
	for id: int in _jobs:
		var existing: Job = _jobs[id]
		if existing.key() != key:
			continue
		if p_job.owner_only and existing.reserved_by == 0:
			existing.owner_only = true
			existing.priority = p_job.priority
		return existing.id
	if not p_job.owner_only and _cooldown.has(key):
		return 0
	p_job.id = _next_id
	_next_id += 1
	p_job.created_tick = now_tick
	_jobs[p_job.id] = p_job
	return p_job.id


## The job [param id], or null when gone.
func job(id: int) -> Job:
	return _jobs.get(id, null)


## Every job, by ascending id.
func jobs() -> Array[Job]:
	var out: Array[Job] = []
	for id: int in _jobs.keys():          # Dictionary keys iterate in insertion order
		out.append(_jobs[id])
	out.sort_custom(func(a: Job, b: Job) -> bool: return a.id < b.id)
	return out


## How many jobs are on the board.
func size() -> int:
	return _jobs.size()


## Gives job [param id] to staff member [param staff_id]. False when the job is
## gone or already reserved.
func reserve(id: int, staff_id: int) -> bool:
	var j: Job = _jobs.get(id, null)
	if j == null or j.reserved_by != 0:
		return false
	j.reserved_by = staff_id
	return true


## Frees job [param id] again (reserved_by = 0).
func release(id: int) -> void:
	var j: Job = _jobs.get(id, null)
	if j != null:
		j.reserved_by = 0


## Removes job [param id] (done).
func complete(id: int) -> void:
	_jobs.erase(id)


## Removes job [param id] as unreachable and cools the key down until
## `now_tick + retry_ticks` (clicked jobs are exempt).
func mark_unreachable(id: int, now_tick: int, retry_ticks: int) -> void:
	var j: Job = _jobs.get(id, null)
	if j == null:
		return
	if not j.owner_only:
		_cooldown[j.key()] = now_tick + retry_ticks
	_jobs.erase(id)


## True when the Owner has an unreserved clicked job to do.
func has_open_clicked() -> bool:
	for id: int in _jobs:
		var entry: Job = _jobs[id]
		if entry.owner_only and entry.reserved_by == 0:
			return true
	return false


## The best job for staff member [param _staff_id] at [param from] on [param map_id]:
## - the Owner, with an open clicked job: the unreserved owner_only job with the
##   LOWEST id, on any map (click order);
## - otherwise: among unreserved jobs on [param map_id] that are not owner_only and
##   fit [param role] (or have no role), the highest priority, then the smallest
##   Manhattan distance to [param from], then the lowest id.
## Null when there is none.
func best_for(_staff_id: int, role: StringName, is_owner: bool, map_id: StringName, from: Vector2i) -> Job:
	var all: Array[Job] = jobs()
	if is_owner and has_open_clicked():
		for entry: Job in all:
			if entry.owner_only and entry.reserved_by == 0:
				return entry
	var best: Job = null
	for candidate: Job in all:
		if candidate.map_id != map_id or candidate.owner_only or candidate.reserved_by != 0:
			continue
		if not (is_owner or candidate.role == role or candidate.role == &""):
			continue
		if best == null or candidate.priority > best.priority \
				or (candidate.priority == best.priority and _distance(candidate, from) < _distance(best, from)) \
				or (candidate.priority == best.priority and _distance(candidate, from) == _distance(best, from)
						and candidate.id < best.id):
			best = candidate
	return best


## JSON-safe dict of the board.
func to_dict() -> Dictionary:
	var list: Array = []
	for entry: Job in jobs():
		list.append(entry.to_dict())
	var cooldown: Dictionary = {}
	for key: String in _cooldown.keys():
		cooldown[key] = _cooldown[key]
	return {"next_id": _next_id, "jobs": list, "cooldown": cooldown}


## Rebuilds a board from [method to_dict].
static func from_dict(data: Dictionary) -> JobBoard:
	var board: JobBoard = JobBoard.new()
	board._next_id = DataRead.as_int(data.get("next_id", 1))
	var cooldown: Dictionary = DataRead.as_dict(data.get("cooldown", {}))
	for key: String in cooldown.keys():
		board._cooldown[key] = DataRead.as_int(cooldown[key], 0)
	var list: Array = DataRead.as_array(data.get("jobs", []))
	for entry: Variant in list:
		var loaded: Job = Job.from_dict(DataRead.as_dict(entry))
		if loaded != null and loaded.id != 0:
			board._jobs[loaded.id] = loaded
			board._next_id = maxi(board._next_id, loaded.id + 1)
	return board


## The Manhattan distance from [param p_job]'s cell to [param from].
static func _distance(p_job: Job, from: Vector2i) -> int:
	return absi(p_job.cell.x - from.x) + absi(p_job.cell.y - from.y)
