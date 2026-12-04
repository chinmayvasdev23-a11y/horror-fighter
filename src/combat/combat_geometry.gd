class_name CombatGeometry
extends RefCounted
# Segment and capsule tests for hit detection (D-04). Closest points between
# segments follow Ericson, Real-Time Collision Detection, section 5.1.9.

const EPSILON: float = 0.000001


static func closest_points_on_segments(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> PackedVector3Array:
	var d1: Vector3 = q1 - p1
	var d2: Vector3 = q2 - p2
	var r: Vector3 = p1 - p2
	var a: float = d1.dot(d1)
	var e: float = d2.dot(d2)
	var f: float = d2.dot(r)
	var s: float = 0.0
	var t: float = 0.0
	if a <= EPSILON and e <= EPSILON:
		return PackedVector3Array([p1, p2])
	if a <= EPSILON:
		s = 0.0
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c: float = d1.dot(r)
		if e <= EPSILON:
			t = 0.0
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b: float = d1.dot(d2)
			var denom: float = a * e - b * b
			if denom > EPSILON:
				s = clampf((b * f - c * e) / denom, 0.0, 1.0)
			else:
				s = 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return PackedVector3Array([p1 + d1 * s, p2 + d2 * t])


static func segment_distance_squared(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var pts: PackedVector3Array = closest_points_on_segments(p1, q1, p2, q2)
	return pts[0].distance_squared_to(pts[1])


static func capsules_overlap(a1: Vector3, b1: Vector3, r1: float, a2: Vector3, b2: Vector3, r2: float) -> bool:
	var reach: float = r1 + r2
	return segment_distance_squared(a1, b1, a2, b2) <= reach * reach


static func closest_point_on_segment(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq <= EPSILON:
		return a
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return a + ab * t


static func horizontal_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
