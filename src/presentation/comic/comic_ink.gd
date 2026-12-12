class_name ComicInk
extends RefCounted
# Shape helpers for comic panels and balloons (S5.6): subdivided outlines (so
# line boil can bend long edges) and the rounded balloon shape.

# A balloon's body is a superellipse of this power: nearly a rectangle with
# soft corners.
const POWER: float = 4.0


# The closed loop `corners` with a point at least every `spacing` pixels.
static func subdivide(corners: PackedVector2Array, spacing: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in corners.size():
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % corners.size()]
		var pieces: int = maxi(1, ceili(a.distance_to(b) / maxf(spacing, 1.0)))
		for k: int in pieces:
			out.append(a.lerp(b, float(k) / float(pieces)))
	return out


static func rect_corners(area: Rect2) -> PackedVector2Array:
	return PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])


# The point of the superellipse inscribed in `area` at `angle` radians.
static func superellipse_point(area: Rect2, angle: float) -> Vector2:
	var half: Vector2 = area.size * 0.5
	var c: float = cos(angle)
	var s: float = sin(angle)
	var exponent: float = 2.0 / POWER
	return area.get_center() + Vector2(signf(c) * pow(absf(c), exponent) * half.x, signf(s) * pow(absf(s), exponent) * half.y)


# Where the ray from the centre along `direction` leaves that superellipse.
static func superellipse_edge(area: Rect2, direction: Vector2) -> Vector2:
	var half: Vector2 = area.size * 0.5
	var d: Vector2 = direction.normalized()
	var sum: float = pow(absf(d.x / maxf(half.x, 0.001)), POWER) + pow(absf(d.y / maxf(half.y, 0.001)), POWER)
	if sum <= 0.0:
		return area.get_center()
	return area.get_center() + d * pow(sum, -1.0 / POWER)
