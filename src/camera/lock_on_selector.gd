class_name LockOnSelector
extends RefCounted
# Lock-on target choice (D-15). Each candidate is a Dictionary with
# "position" (Vector3), "weight" (float), "lower_limb" (bool) and optionally
# "visible" (bool, default true). Score = 0.6 x distance score +
# 0.4 x screen-angle score, times the socket weight; close to a giant, lower
# limbs get a bonus so the camera frames what the player can hit.

const DISTANCE_WEIGHT: float = 0.6
const ANGLE_WEIGHT: float = 0.4
const LOWER_LIMB_BONUS: float = 0.25


static func score(cam_pos: Vector3, cam_forward: Vector3, point: Vector3, max_distance: float, max_angle_deg: float) -> float:
	var to_point: Vector3 = point - cam_pos
	var dist: float = to_point.length()
	if dist < 0.01 or dist > max_distance:
		return -1.0
	var angle: float = rad_to_deg(cam_forward.angle_to(to_point))
	if angle > max_angle_deg:
		return -1.0
	return DISTANCE_WEIGHT * (1.0 - dist / max_distance) + ANGLE_WEIGHT * (1.0 - angle / max_angle_deg)


static func pick(cam_pos: Vector3, cam_forward: Vector3, candidates: Array[Dictionary], player_pos: Vector3, max_distance: float = 30.0, max_angle_deg: float = 75.0, close_range: float = 6.0) -> int:
	var best: int = -1
	var best_score: float = -1.0
	for i: int in candidates.size():
		var c: Dictionary = candidates[i]
		if not bool(c.get("visible", true)):
			continue
		var p: Vector3 = c.get("position", Vector3.ZERO)
		var s: float = score(cam_pos, cam_forward, p, max_distance, max_angle_deg)
		if s < 0.0:
			continue
		s *= float(c.get("weight", 1.0))
		if bool(c.get("lower_limb", false)) and CombatGeometry.horizontal_distance(player_pos, p) < close_range:
			s += LOWER_LIMB_BONUS
		if s > best_score:
			best_score = s
			best = i
	return best


static func cycle(cam_pos: Vector3, cam_right: Vector3, candidates: Array[Dictionary], current: int, direction: int) -> int:
	# Next candidate to the right (direction > 0) or left, wrapping around.
	if candidates.is_empty():
		return -1
	var order: Array[int] = []
	for i: int in candidates.size():
		order.append(i)
	var lateral: Callable = func(i: int) -> float:
		var p: Vector3 = candidates[i].get("position", Vector3.ZERO)
		return (p - cam_pos).dot(cam_right)
	order.sort_custom(func(a: int, b: int) -> bool: return lateral.call(a) < lateral.call(b))
	var at: int = order.find(current)
	if at < 0:
		return order[0]
	var step: int = 1 if direction > 0 else -1
	return order[posmod(at + step, order.size())]
