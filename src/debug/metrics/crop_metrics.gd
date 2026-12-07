class_name CropMetrics
extends MetricSource
## Crop metrics for balance runs (M1-03): planted, wet and ready tiles, units
## harvested so far and units waiting in plot outputs ([CropSystem]).


## See [method MetricSource.source_id].
func source_id() -> StringName:
	return &"crops"


## See [method MetricSource.columns].
func columns() -> PackedStringArray:
	return PackedStringArray(["crop_tiles_planted", "crop_tiles_wet", "crop_tiles_ready",
			"crop_units_harvested", "crop_units_waiting"])


## See [method MetricSource.sample].
func sample(world: SimWorld) -> Array:
	var crops: CropSystem = CropSystem.of(world)
	if crops == null:
		return [0, 0, 0, 0, 0]
	var planted: int = 0
	var wet: int = 0
	var ready: int = 0
	var waiting: int = 0
	for plot: CropPlot in crops.plots():
		for i: int in plot.tile_count():
			if plot.crop[i].is_empty():
				continue
			planted += 1
			if plot.is_wet(i):
				wet += 1
			if plot.is_ready(i):
				ready += 1
		for s: ItemStack in plot.output.stacks:
			waiting += s.qty
	return [planted, wet, ready, crops.harvested(), waiting]
