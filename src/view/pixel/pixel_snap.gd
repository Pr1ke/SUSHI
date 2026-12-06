class_name PixelSnap
extends RefCounted
## Pure maths for stable pixels with an orthographic camera (ART §4a).
##
## The camera's position is snapped to the texel grid of its view plane, so a
## static object always lands on the same internal pixels while the camera
## pans: no shimmer. The part of the movement that was snapped away (less than
## one texel) is returned as an image offset; the PixelViewport shifts the
## upscaled picture by it, so panning still looks smooth.
##
## The grid is anchored to the world origin, projected on the camera's right
## and up axes, and aligned so that the viewport's pixel *edges* lie on it.
## Shaders use the same grid for pixel-exact texture detail
## (`pixel_detail.gdshaderinc`, `pd_pixel()`).


## World size of one internal pixel for an orthographic camera of `ortho_size`
## (Camera3D.size, which is the full height with KEEP_HEIGHT) drawing into a
## viewport `viewport_px` pixels big.
static func texel_size(ortho_size: float, viewport_px: Vector2i, keep_height: bool = true) -> float:
	var extent: int = viewport_px.y if keep_height else viewport_px.x
	return ortho_size / float(maxi(extent, 1))


## How far (in texels, along the camera's right and up axes) `xform` sits past
## the nearest grid position. Each component is in [-0.5, 0.5].
static func remainder(xform: Transform3D, texel: float, viewport_px: Vector2i) -> Vector2:
	var right: Vector3 = xform.basis.x.normalized()
	var up: Vector3 = xform.basis.y.normalized()
	var u: float = xform.origin.dot(right) / texel
	var v: float = xform.origin.dot(up) / texel
	# The left (bottom) viewport edge sits half the viewport away from the
	# centre; snap that edge to a whole texel.
	var eu: float = u - float(viewport_px.x) * 0.5
	var ev: float = v - float(viewport_px.y) * 0.5
	return Vector2(eu - roundf(eu), ev - roundf(ev))


## Returns `xform` moved onto the texel grid (see remainder()).
static func snapped(xform: Transform3D, texel: float, viewport_px: Vector2i) -> Transform3D:
	var r: Vector2 = remainder(xform, texel, viewport_px)
	var out: Transform3D = xform
	out.origin -= xform.basis.x.normalized() * r.x * texel + xform.basis.y.normalized() * r.y * texel
	return out


## Screen offset (in screen pixels, y down) to draw the upscaled image at, so
## the snapped camera's picture lines up with where the unsnapped camera would
## have drawn it. `pixel_scale` is screen pixels per internal pixel. Rounded to
## whole screen pixels so the upscale stays crisp.
static func image_offset(rem: Vector2, pixel_scale: int) -> Vector2:
	# The snapped camera sits rem.x texels left of where it should: the world
	# shows rem.x texels too far right, so draw the image that much left. On
	# the up axis the world shows too high, so draw it lower (screen y down).
	return Vector2(roundf(-rem.x * float(pixel_scale)), roundf(rem.y * float(pixel_scale)))
