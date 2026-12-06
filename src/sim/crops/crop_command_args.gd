class_name CropCommandArgs
extends RefCounted
## Shared argument readers of the crop commands.


## A rectangle from [code][x, y, w, h][/code]; an empty one when missing or malformed.
static func read_area(value: Variant) -> Rect2i:
	var a: Array = DataRead.as_array(value)
	if a.size() != 4:
		return Rect2i()
	return Rect2i(DataRead.as_int(a[0]), DataRead.as_int(a[1]), DataRead.as_int(a[2]), DataRead.as_int(a[3]))


## [code][x, y, w, h][/code] of [param area].
static func write_area(area: Rect2i) -> Array:
	return [area.position.x, area.position.y, area.size.x, area.size.y]
