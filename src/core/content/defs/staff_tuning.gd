class_name StaffTuning
extends RefCounted
## The staff, jobs and pathing tuning numbers (CONTENT §1): the [code]staff[/code]
## section of [code]data/balance.json[/code], read into [member BalanceDef.staff].
## Built by M1-06 for the job and pathing systems (PathPlanner, PathGrid).

# --- walking and scanning --------------------------------------------------------
## Tiles a staff member walks per game minute (1.33 = 1.6 tiles per real second at 1x).
var walk_tiles_per_min: float = 0.0
## Most path requests PathPlanner serves in one tick; the rest wait in its queue.
var path_requests_per_tick: int = 0
## Game ticks between re-assignments of idle staff to jobs.
var assign_interval_ticks: int = 0
## Game ticks between scans for unstaffed jobs.
var scan_interval_ticks: int = 0
## Most work posts one scan looks at.
var max_posts_per_scan: int = 0
## Game minutes before an unreachable job is retried.
var unreachable_retry_minutes: float = 0.0
## Game minutes a staff member spends walking between maps.
var map_transfer_minutes: float = 0.0
## Work-speed gain per skill level above 1 (a fraction, applied in [member work_minutes]).
var skill_speed_step: float = 0.0
## Refill a feed hopper when it falls below this share of its capacity.
var feed_refill_below: float = 0.0
## Post an auto-harvest job once at least this share of a tank's cohort is at
## the species' market weight (M1-06, CONTENT 1).
var auto_harvest_share: float = 0.0
## Jobs one fast-forward step of [method SimSystem.fast_forward] advances.
var ff_jobs_per_step: int = 0

# --- shifts ------------------------------------------------------------------------
## Hours the farm staff works (06:00-18:00 in the data).
var farm_shift: TimeWindow = TimeWindow.new()
## Minutes before opening and after closing a restaurant staff member may work.
var restaurant_shift_margin_minutes: int = 0

# --- jobs --------------------------------------------------------------------------
## Priority of each job type; higher runs first. See [constant PRIORITY_KEYS].
var job_priority: Dictionary[StringName, int] = {}
## Game minutes one unit of a job takes at skill 1. plant and harvest_plot are per
## tile; haul is per pickup and again per drop. See [constant WORK_KEYS].
var work_minutes: Dictionary[StringName, float] = {}
## The fixed hire candidates of M1 (the hiring board is M2-14).
var hire_candidates: Array[StaffCandidateDef] = []

## Job types with a priority in [member job_priority], in file order.
const PRIORITY_KEYS: Array[StringName] = [&"clicked", &"feed", &"serve", &"cook", &"harvest_tank", &"harvest_plot", &"operate", &"water", &"flood", &"clear", &"wash", &"haul"]
## Job types with a work time in [member work_minutes], in file order.
const WORK_KEYS: Array[StringName] = [&"feed", &"harvest_tank", &"plant", &"harvest_plot", &"water", &"flood", &"haul"]


## Reads the staff section entry [param r] (the caller finishes the reader).
static func read(r: ContentEntryReader) -> StaffTuning:
	var t: StaffTuning = StaffTuning.new()
	t.walk_tiles_per_min = r.req_float("walk_tiles_per_min", 0.0, 100.0, true)
	t.path_requests_per_tick = r.req_int("path_requests_per_tick", 1, 1000)
	t.assign_interval_ticks = r.req_int("assign_interval_ticks", 1, 600)
	t.scan_interval_ticks = r.req_int("scan_interval_ticks", 1, 6000)
	t.max_posts_per_scan = r.req_int("max_posts_per_scan", 1, 10000)
	t.unreachable_retry_minutes = r.req_float("unreachable_retry_minutes", 0.0, 1440.0)
	t.map_transfer_minutes = r.req_float("map_transfer_minutes", 0.0, 120.0)
	t.skill_speed_step = r.req_float("skill_speed_step", 0.0, 1.0)
	t.feed_refill_below = r.req_float("feed_refill_below", 0.0, 1.0)
	t.auto_harvest_share = r.req_float("auto_harvest_share", 0.0, 1.0, true)
	t.ff_jobs_per_step = r.req_int("ff_jobs_per_step", 0, 100)
	t._read_nested(r)
	return t


## Reads the nested objects (farm_shift, job_priority, work_minutes,
## hire_candidates) and the simple fields after them.
func _read_nested(r: ContentEntryReader) -> void:
	var o: ContentEntryReader = r.object("farm_shift", true)
	if o:
		TimeWindow.read_into(farm_shift, o)
		o.finish()
	restaurant_shift_margin_minutes = r.req_int("restaurant_shift_margin_minutes", 0, 240)
	var priority: ContentEntryReader = r.object("job_priority", true)
	if priority:
		for key: StringName in PRIORITY_KEYS:
			job_priority[key] = priority.req_int(String(key), 0, 1000)
		priority.finish()
	var work: ContentEntryReader = r.object("work_minutes", true)
	if work:
		for key: StringName in WORK_KEYS:
			work_minutes[key] = work.req_float(String(key), 0.0, 600.0)
		work.finish()
	for c: ContentEntryReader in r.objects("hire_candidates", true):
		hire_candidates.append(StaffCandidateDef.read(c))
		c.finish()
