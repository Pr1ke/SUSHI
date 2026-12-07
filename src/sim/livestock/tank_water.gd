class_name TankWater
extends RefCounted
## The water inside one container (GDD §8.2): what the fish live in. Owned by a
## [TankState]; advanced by [LivestockModel].
##
## Until M2-01 the water comes from the placeholder rule in [WaterLink]: a tank is
## either connected to a source (its water moves toward the source's) or not
## (it drifts toward bad water).

## Water temperature, °C.
var temp_c: float = 0.0
## Dissolved oxygen, mg/L.
var oxygen: float = 0.0
## Waste nutrients, 0 (clean) to 100.
var nutrients: float = 0.0
## Clarity, 0 (murky) to 1 (clear).
var clarity: float = 1.0
## Pathogen load, 0 to 1.
var pathogens: float = 0.0
## Water type: [code]&"salt"[/code], [code]&"fresh"[/code] or [code]&"brackish"[/code]
## (a mix of both, see [WaterLink]).
var salinity: StringName = &"salt"


## Clean sea water from the balance placeholders ([member LivestockTuning.sea_temp_c]...).
## New tanks start filled with it.
static func clean_sea(tuning: LivestockTuning) -> TankWater:
	var w: TankWater = TankWater.new()
	w.temp_c = tuning.sea_temp_c
	w.oxygen = tuning.source_oxygen
	w.nutrients = 0.0
	w.clarity = tuning.sea_clarity
	w.pathogens = 0.0
	w.salinity = &"salt"
	return w


## Mixes [param fraction] (0..1) of [param fresh] into this water. Temperature,
## oxygen, nutrients, clarity and pathogens blend linearly; the water type
## becomes [param fresh]'s when it differs and more than half is replaced,
## otherwise a differing type makes it brackish.
func mix_in(fresh: TankWater, fraction: float) -> void:
	var f: float = clampf(fraction, 0.0, 1.0)
	temp_c = lerpf(temp_c, fresh.temp_c, f)
	oxygen = lerpf(oxygen, fresh.oxygen, f)
	nutrients = lerpf(nutrients, fresh.nutrients, f)
	clarity = lerpf(clarity, fresh.clarity, f)
	pathogens = lerpf(pathogens, fresh.pathogens, f)
	if fresh.salinity != salinity:
		salinity = fresh.salinity if f > 0.5 else &"brackish"


## An independent copy.
func duplicate_water() -> TankWater:
	return TankWater.from_dict(to_dict())


## The saved form.
func to_dict() -> Dictionary:
	return {
		"temp_c": ExactFloat.encode(temp_c), "oxygen": ExactFloat.encode(oxygen),
		"nutrients": ExactFloat.encode(nutrients),
		"clarity": ExactFloat.encode(clarity), "pathogens": ExactFloat.encode(pathogens), "salinity": String(salinity),
	}


## Rebuilds water from [method to_dict].
static func from_dict(data: Dictionary) -> TankWater:
	var w: TankWater = TankWater.new()
	w.temp_c = ExactFloat.decode(data.get("temp_c"))
	w.oxygen = ExactFloat.decode(data.get("oxygen"))
	w.nutrients = ExactFloat.decode(data.get("nutrients"))
	w.clarity = ExactFloat.decode(data.get("clarity"), 1.0)
	w.pathogens = ExactFloat.decode(data.get("pathogens"))
	w.salinity = DataRead.as_string_name(data.get("salinity"), &"salt")
	return w
