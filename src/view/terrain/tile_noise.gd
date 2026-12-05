class_name TileNoise
extends RefCounted
## Deterministic integer hash and value noise over tile coordinates.
##
## Pure functions with no global RNG, so a placeholder map or a colour jitter
## comes out the same on every run and every machine.


## A stable pseudo-random value in [0, 1) for tile (x, y) and a salt.
static func hash01(x: int, y: int, salt: int = 0) -> float:
	var h: int = x * 374761393 + y * 668265263 + salt * 1442695041
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65536.0


## Smooth value noise in [0, 1): `hash01` on a lattice with `cell` tiles
## between points, blended with a smoothstep.
static func value_noise(x: float, y: float, cell: float, salt: int = 0) -> float:
	var gx: float = x / cell
	var gy: float = y / cell
	var ix: int = floori(gx)
	var iy: int = floori(gy)
	var fx: float = gx - float(ix)
	var fy: float = gy - float(iy)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var top: float = lerpf(hash01(ix, iy, salt), hash01(ix + 1, iy, salt), fx)
	var bottom: float = lerpf(hash01(ix, iy + 1, salt), hash01(ix + 1, iy + 1, salt), fx)
	return lerpf(top, bottom, fy)
