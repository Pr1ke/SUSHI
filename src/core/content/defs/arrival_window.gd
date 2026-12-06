class_name ArrivalWindow
extends TimeWindow
## A customer segment's arrival peak (CONTENT §8, "When"):
## [code]{"days": "weekdays", "from": "11:30", "to": "13:30", "strength": "strong"}[/code].

## Which days it applies to.
const DAYS: Array[StringName] = [&"all", &"weekdays", &"weekends"]
## How strong the peak is. CONTENT only says "strong" and "light"; turning these
## into arrival weights is the customer system's job (M1-10).
const STRENGTHS: Array[StringName] = [&"light", &"normal", &"strong"]

## One of [constant DAYS].
var days: StringName = &"all"
## One of [constant STRENGTHS]; [code]normal[/code] when left out.
var strength: StringName = &"normal"


## Reads the list [param field] of [param r] (required lists need one window).
static func read_arrivals(r: ContentEntryReader, field: String, required: bool) -> Array[ArrivalWindow]:
	var out: Array[ArrivalWindow] = []
	for child: ContentEntryReader in r.objects(field, required):
		var window: ArrivalWindow = ArrivalWindow.new()
		TimeWindow.read_into(window, child)
		window.days = child.req_enum("days", DAYS)
		window.strength = child.opt_enum("strength", STRENGTHS, &"normal")
		child.finish()
		out.append(window)
	return out
