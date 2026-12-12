class_name CustomerTuning
extends RefCounted
## The customer flow tuning numbers (CONTENT §8, M1-10 design §2): the
## [code]customers[/code] section of [code]data/balance.json[/code], read into
## [member BalanceDef.customers]. Built by M1-10 for arrivals, seats, satisfaction
## and reviews (P04b).

# --- arrival strengths -----------------------------------------------------------
## The time-of-day curve of an active arrival window, by strength (keys
## [constant STRENGTH_KEYS]).
var arrival_strength: Dictionary[StringName, float] = {}
## The curve while open with no window active.
var arrival_off_peak: float = 0.0
## Customers alive at once across all restaurants (TECH §4.5); arrivals past it
## are turned away.
var max_customers: int = 0
## Tiles of the queue line, one member per tile.
var queue_tiles: int = 0
## Tiles a customer walks per game minute (the same speed as staff, CONTENT §1).
var walk_tiles_per_min: float = 0.0

# --- the flow ---------------------------------------------------------------------
## Game minutes from sitting down to the tickets.
var order_minutes: float = 0.0
## Game minutes a group waits seated without all plates before walking out.
var serve_wait_max_minutes: float = 0.0
## Game minutes a group eats.
var eat_minutes: float = 0.0
## Game minutes after which a group that is still around leaves (reason [code]stuck[/code]).
var max_stay_minutes: float = 0.0
## The share of patience left (in the queue) or of the serve wait left (seated)
## at which a group turns impatient.
var impatient_at: float = 0.0

# --- reviews ----------------------------------------------------------------------
## Chance a group that ate posts a review (walkouts always do).
var review_chance: float = 0.0
## Reviews kept per restaurant, the newest last.
var reviews_kept: int = 0

# --- satisfaction -------------------------------------------------------------------
## Game minutes of waiting (queue + serve) before the wait score starts to fall.
var wait_grace_minutes: float = 0.0
## Menu size at which the variety score is full (GDD §9.5).
var variety_full_dishes: int = 0
## Seat score when the group is not on a preferred seat kind.
var seat_mismatch: float = 0.0
## Satisfaction points per member whose first pick was sold out.
var sold_out_penalty: float = 0.0
## Order weight per matching like.
var like_weight: float = 0.0
## The satisfaction score weights (keys [constant WEIGHT_KEYS]); must sum to 1.
var satisfaction_weights: Dictionary[StringName, float] = {}

## Arrival window strengths in [member arrival_strength], in file order.
const STRENGTH_KEYS: Array[StringName] = [&"light", &"normal", &"strong"]
## Satisfaction components with a weight in [member satisfaction_weights], in file order.
const WEIGHT_KEYS: Array[StringName] = [&"wait", &"quality", &"freshness", &"price", &"variety", &"seat"]


## Reads the customers section entry [param r] (the caller finishes the reader).
static func read(r: ContentEntryReader) -> CustomerTuning:
	var t: CustomerTuning = CustomerTuning.new()
	var strengths: ContentEntryReader = r.object("arrival_strength", true)
	if strengths:
		for key: StringName in STRENGTH_KEYS:
			t.arrival_strength[key] = strengths.req_float(String(key), 0.0, 1.0)
		strengths.finish()
	t.arrival_off_peak = r.req_float("arrival_off_peak", 0.0, 1.0)
	t.max_customers = r.req_int("max_customers", 1, 1000)
	t.queue_tiles = r.req_int("queue_tiles", 1, 64)
	t.walk_tiles_per_min = r.req_float("walk_tiles_per_min", 0.0, 100.0, true)
	t.order_minutes = r.req_float("order_minutes", 0.0, 600.0, true)
	t.serve_wait_max_minutes = r.req_float("serve_wait_max_minutes", 0.0, 1440.0, true)
	t.eat_minutes = r.req_float("eat_minutes", 0.0, 1440.0, true)
	t.max_stay_minutes = r.req_float("max_stay_minutes", 0.0, 10080.0, true)
	t.impatient_at = r.req_float("impatient_at", 0.0, 1.0)
	t.review_chance = r.req_float("review_chance", 0.0, 1.0)
	t.reviews_kept = r.req_int("reviews_kept", 1, 10000)
	t.wait_grace_minutes = r.req_float("wait_grace_minutes", 0.0, 1440.0)
	t.variety_full_dishes = r.req_int("variety_full_dishes", 1, 1000)
	t.seat_mismatch = r.req_float("seat_mismatch", 0.0, 1.0)
	t.sold_out_penalty = r.req_float("sold_out_penalty", 0.0, 1000.0)
	t.like_weight = r.req_float("like_weight", 0.0, 100.0)
	t._read_weights(r)
	return t


## Reads the satisfaction weights and checks that they sum to 1 (± 0.001).
func _read_weights(r: ContentEntryReader) -> void:
	var weights: ContentEntryReader = r.object("satisfaction_weights", true)
	if weights == null:
		return
	var total: float = 0.0
	for key: StringName in WEIGHT_KEYS:
		var value: float = weights.req_float(String(key), 0.0, 1.0)
		satisfaction_weights[key] = value
		total += value
	weights.finish()
	if absf(total - 1.0) > 0.001:
		r.error("satisfaction_weights", "must sum to 1, got %.3f" % total)
