class_name RestaurantStats
extends RefCounted
## Counters of one restaurant's customer flow since the save started (M1-10
## design §3). Nobody resets them yet; M3 adds day buckets. Saved with the
## restaurant ([member RestaurantState.stats]).

## Groups that arrived.
var arrived: int = 0
## Groups that reached their seats (state ORDERING).
var seated: int = 0
## Plates served (all members of a group counted as they are served).
var served_plates: int = 0
## Groups that finished eating and paid.
var ate: int = 0
## Groups that gave up in the queue (reason [code]patience[/code]).
var left_patience: int = 0
## Groups that walked out of the seat while waiting (reason [code]walkout[/code]).
var walked_out: int = 0
## Groups turned away because the restaurant was full (customers or queue).
var turned_away: int = 0
## Groups sent home when the restaurant closed (reason [code]closed[/code]).
var closed_out: int = 0
## Groups that could not order anything (reason [code]no_dish[/code]).
var no_dish: int = 0
## Groups the watchdog kicked out (reason [code]stuck[/code]).
var stuck: int = 0
## Coins paid by finished groups (sales ledger).
var revenue: float = 0.0


## JSON-safe form (the revenue through [ExactFloat]).
func to_dict() -> Dictionary:
	return {
		"arrived": arrived,
		"seated": seated,
		"served_plates": served_plates,
		"ate": ate,
		"left_patience": left_patience,
		"walked_out": walked_out,
		"turned_away": turned_away,
		"closed_out": closed_out,
		"no_dish": no_dish,
		"stuck": stuck,
		"revenue": ExactFloat.encode(revenue),
	}


## Rebuilds the counters from [method to_dict] output.
static func from_dict(d: Dictionary) -> RestaurantStats:
	var s: RestaurantStats = RestaurantStats.new()
	s.arrived = DataRead.as_int(d.get("arrived"))
	s.seated = DataRead.as_int(d.get("seated"))
	s.served_plates = DataRead.as_int(d.get("served_plates"))
	s.ate = DataRead.as_int(d.get("ate"))
	s.left_patience = DataRead.as_int(d.get("left_patience"))
	s.walked_out = DataRead.as_int(d.get("walked_out"))
	s.turned_away = DataRead.as_int(d.get("turned_away"))
	s.closed_out = DataRead.as_int(d.get("closed_out"))
	s.no_dish = DataRead.as_int(d.get("no_dish"))
	s.stuck = DataRead.as_int(d.get("stuck"))
	s.revenue = ExactFloat.decode(d.get("revenue"))
	return s
