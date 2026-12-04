class_name TwoBoneIK
extends RefCounted
# Analytic two-bone IK (build plan S2.9, TD 8.8). Pure maths on positions, no
# nodes. Given the current root, mid (knee) and tip (foot) positions it
# returns new mid and tip positions that keep both segment lengths, with the
# bend pointing toward the pole. The target distance is clamped to 0.999 of
# the full reach and to a minimum fold so the solution never degenerates.

const MAX_REACH_FACTOR: float = 0.999
const MIN_FOLD_FACTOR: float = 0.05


# Returns {"mid": Vector3, "tip": Vector3, "reached": bool}. reached is false
# when the target was beyond the maximum reach and had to be clamped.
static func solve(root: Vector3, mid: Vector3, tip: Vector3, target: Vector3, pole: Vector3) -> Dictionary:
	var l1: float = root.distance_to(mid)
	var l2: float = mid.distance_to(tip)
	var total: float = l1 + l2
	var to_target: Vector3 = target - root
	var raw_dist: float = to_target.length()
	var dir: Vector3 = Vector3(0.0, -1.0, 0.0)
	if raw_dist > 0.00001:
		dir = to_target / raw_dist
	var max_reach: float = total * MAX_REACH_FACTOR
	var min_reach: float = maxf(absf(l1 - l2) * 1.001, total * MIN_FOLD_FACTOR)
	min_reach = minf(min_reach, max_reach)
	var reached: bool = raw_dist <= max_reach
	var dist: float = clampf(raw_dist, min_reach, max_reach)
	if dist < 0.00001:
		return {"mid": mid, "tip": tip, "reached": reached}
	# Bend direction: the pole's component perpendicular to the root-target line.
	var pole_vec: Vector3 = pole - root
	var bend: Vector3 = pole_vec - dir * pole_vec.dot(dir)
	if bend.length_squared() < 0.0000001:
		var fallback: Vector3 = (mid - root) - dir * (mid - root).dot(dir)
		if fallback.length_squared() < 0.0000001:
			fallback = dir.cross(Vector3.RIGHT)
			if fallback.length_squared() < 0.0000001:
				fallback = dir.cross(Vector3.UP)
		bend = fallback
	bend = bend.normalized()
	var along: float = (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var height: float = sqrt(maxf(l1 * l1 - along * along, 0.0))
	var new_mid: Vector3 = root + dir * along + bend * height
	var new_tip: Vector3 = root + dir * dist
	return {"mid": new_mid, "tip": new_tip, "reached": reached}
