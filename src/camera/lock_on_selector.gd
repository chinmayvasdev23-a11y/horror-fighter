class_name LockOnSelector
extends RefCounted
# Lock-on target choice (D-15). Each candidate is a Dictionary with
# "position" (Vector3), "weight" (float), "lower_limb" (bool) and optionally
# "visible" (bool, default true). Score = 0.6 x distance score +
# 0.4 x screen-angle score, times the socket weight; close to a giant, lower
# limbs get a bonus so the camera frames what the player can hit.
# Version 2 (S3.14): candidates may carry "actor" and "priority". When a lock
# starts, the best-scoring candidate picks the actor; on that actor the point
# with the highest priority wins, score breaking ties. retarget() moves a lock
# whose point was disabled (phase change, broken part) to another point of
# the same actor.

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
	var scores: Array[float] = []
	var best: int = -1
	var best_score: float = -1.0
	for i: int in candidates.size():
		var c: Dictionary = candidates[i]
		var s: float = -1.0
		if bool(c.get("visible", true)):
			var p: Vector3 = c.get("position", Vector3.ZERO)
			s = score(cam_pos, cam_forward, p, max_distance, max_angle_deg)
			if s >= 0.0:
				s *= float(c.get("weight", 1.0))
				if bool(c.get("lower_limb", false)) and CombatGeometry.horizontal_distance(player_pos, p) < close_range:
					s += LOWER_LIMB_BONUS
		scores.append(s)
		if s > best_score:
			best_score = s
			best = i
	if best < 0:
		return -1
	return _top_priority_of_actor(candidates, scores, best)


static func _top_priority_of_actor(candidates: Array[Dictionary], scores: Array[float], best: int) -> int:
	# Among the scored points of the best candidate's actor: highest priority,
	# then highest score.
	var actor: Variant = candidates[best].get("actor")
	var chosen: int = best
	var chosen_priority: int = int(candidates[best].get("priority", 0))
	for i: int in candidates.size():
		if i == best or scores[i] < 0.0 or candidates[i].get("actor") != actor:
			continue
		var priority: int = int(candidates[i].get("priority", 0))
		if priority > chosen_priority or (priority == chosen_priority and scores[i] > scores[chosen]):
			chosen = i
			chosen_priority = priority
	return chosen


static func retarget(candidates: Array[Dictionary], actor: Variant, last_position: Vector3) -> int:
	# The point of `actor` to move a lock to when its point was disabled:
	# highest priority, then nearest to where the old point was. -1 when the
	# actor has no point left.
	var chosen: int = -1
	var chosen_priority: int = 0
	var chosen_dist: float = INF
	for i: int in candidates.size():
		var c: Dictionary = candidates[i]
		if c.get("actor") != actor or not bool(c.get("visible", true)):
			continue
		var priority: int = int(c.get("priority", 0))
		var p: Vector3 = c.get("position", Vector3.ZERO)
		var dist: float = p.distance_to(last_position)
		if chosen < 0 or priority > chosen_priority or (priority == chosen_priority and dist < chosen_dist):
			chosen = i
			chosen_priority = priority
			chosen_dist = dist
	return chosen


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
