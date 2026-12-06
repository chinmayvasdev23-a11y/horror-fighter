class_name HitDetector
extends RefCounted
# Swept-capsule hit detection (D-04, technical design §4.5).
# For each hit group live during the tick, the attack capsule is evaluated at
# the previous and current action times and split into sub-steps:
#   n = clamp(ceil(max endpoint travel / (radius * 0.5)), 1, MAX_SUBSTEPS)
# Each sub-step is tested against every hurt capsule of every enemy target.
# The first sub-step that touches a target wins, and within it the region
# with the highest priority (then the nearest). HitHistory enforces max hits
# and the re-hit cooldown.
#
# socket_lookup(socket: StringName, alpha: float) -> Vector3 supplies world
# positions for SOCKETS sweeps, interpolated between the previous (alpha 0)
# and current (alpha 1) tick. los_check(from: Vector3, to: Vector3) -> bool
# returns true when nothing blocks the line. cover_check(from: Vector3,
# to: Vector3, target_id: StringName) -> bool returns true when no arena cover
# lies on the segment (S3.15c): unlike los_check it applies to every sweep, and
# a hurt capsule reached only through cover is not touched. All are optional.

const MAX_SUBSTEPS: int = 8
# Longer than any fighter is tall, so the attacker's axis reaches every sweep.
const AXIS_HALF_HEIGHT: float = 100.0


static func substep_count(prev_a: Vector3, prev_b: Vector3, cur_a: Vector3, cur_b: Vector3, radius: float) -> int:
	var travel: float = maxf(prev_a.distance_to(cur_a), prev_b.distance_to(cur_b))
	if radius <= 0.0:
		return MAX_SUBSTEPS
	return clampi(int(ceil(travel / (radius * 0.5))), 1, MAX_SUBSTEPS)


static func detect(
		attacker_id: StringName,
		attacker_team: int,
		executor: ActionExecutor,
		xform_prev: Transform3D,
		xform_now: Transform3D,
		targets: Array[HurtTarget],
		socket_lookup: Callable = Callable(),
		los_check: Callable = Callable(),
		cover_check: Callable = Callable()) -> Array[HitContact]:
	var contacts: Array[HitContact] = []
	var action: ActionDefinition = executor.action
	if action == null:
		return contacts
	var t0: float = executor.previous_time
	var t1: float = executor.time
	for group: int in executor.live_hit_groups():
		var window: ActiveWindow = executor.window_for_group(group)
		if window == null:
			continue
		# Clamp the evaluated span to the window so short windows still count.
		var span_start: float = maxf(t0, window.start)
		var span_end: float = minf(t1, window.end)
		if span_end < span_start:
			span_end = span_start
		for sweep: SweptVolume in action.sweeps_for_group(group):
			if sweep == null:
				continue
			_detect_sweep(attacker_id, attacker_team, executor, window, sweep, span_start, span_end, t0, t1, xform_prev, xform_now, targets, socket_lookup, los_check, cover_check, contacts)
	return contacts


static func _alpha_for(time: float, t0: float, t1: float) -> float:
	if t1 - t0 <= 0.000001:
		return 1.0
	return clampf((time - t0) / (t1 - t0), 0.0, 1.0)


static func _capsule_at(sweep: SweptVolume, window: ActiveWindow, time: float, alpha: float, xform_prev: Transform3D, xform_now: Transform3D, socket_lookup: Callable) -> PackedVector3Array:
	if sweep.mode == SweptVolume.Mode.SOCKETS:
		if not socket_lookup.is_valid():
			return PackedVector3Array()
		var pa: Vector3 = socket_lookup.call(sweep.socket_a, alpha)
		var pb: Vector3 = socket_lookup.call(sweep.socket_b, alpha)
		return PackedVector3Array([pa, pb])
	var u: float = 1.0
	if window.length() > 0.000001:
		u = (time - window.start) / window.length()
	var xform: Transform3D = xform_prev.interpolate_with(xform_now, alpha)
	return SweepEvaluator.world_capsule(sweep, u, xform)


static func _detect_sweep(
		attacker_id: StringName,
		attacker_team: int,
		executor: ActionExecutor,
		window: ActiveWindow,
		sweep: SweptVolume,
		span_start: float,
		span_end: float,
		t0: float,
		t1: float,
		xform_prev: Transform3D,
		xform_now: Transform3D,
		targets: Array[HurtTarget],
		socket_lookup: Callable,
		los_check: Callable,
		cover_check: Callable,
		contacts: Array[HitContact]) -> void:
	var first: PackedVector3Array = _capsule_at(sweep, window, span_start, _alpha_for(span_start, t0, t1), xform_prev, xform_now, socket_lookup)
	var last: PackedVector3Array = _capsule_at(sweep, window, span_end, _alpha_for(span_end, t0, t1), xform_prev, xform_now, socket_lookup)
	if first.size() < 2 or last.size() < 2:
		return
	var steps: int = 1
	if sweep.mode == SweptVolume.Mode.SHOCKWAVE:
		var r0: float = first[0].distance_to(first[1])
		var r1: float = last[0].distance_to(last[1])
		steps = clampi(int(ceil(absf(r1 - r0) / maxf(sweep.radius * 0.5, 0.01))), 1, MAX_SUBSTEPS)
	else:
		steps = substep_count(first[0], first[1], last[0], last[1], sweep.radius)
	var hit_this_call: Dictionary = {}
	var previous_capsule: PackedVector3Array = first
	for k: int in range(1, steps + 1):
		var frac: float = float(k) / float(steps)
		var time: float = lerpf(span_start, span_end, frac)
		var alpha: float = _alpha_for(time, t0, t1)
		var capsule: PackedVector3Array = _capsule_at(sweep, window, time, alpha, xform_prev, xform_now, socket_lookup)
		if capsule.size() < 2:
			continue
		var xform: Transform3D = xform_prev.interpolate_with(xform_now, alpha)
		for target: HurtTarget in targets:
			if target == null or target.team == attacker_team or target.actor_id == attacker_id:
				continue
			if hit_this_call.has(target.actor_id):
				continue
			if not executor.hit_history.can_hit(sweep.hit_group, target.actor_id, time, sweep.max_hits, sweep.rehit_cooldown):
				continue
			var best: WorldCapsule = null
			var best_point: Vector3 = Vector3.ZERO
			var best_dist: float = INF
			for hc: WorldCapsule in target.capsules:
				var result: Array = _touch(sweep, capsule, xform, hc)
				if result.is_empty():
					continue
				if cover_check.is_valid() and _behind_cover(cover_check, target.actor_id, xform, capsule, result[0]):
					continue
				var dist: float = result[1]
				var better: bool = best == null
				if not better:
					var p_new: int = hc.def.priority if hc.def != null else 0
					var p_old: int = best.def.priority if best.def != null else 0
					better = p_new > p_old or (p_new == p_old and dist < best_dist)
				if better:
					best = hc
					best_point = result[0]
					best_dist = dist
			if best == null:
				continue
			if sweep.check_line_of_sight and los_check.is_valid():
				var clear: bool = los_check.call(xform.origin + Vector3.UP, best_point)
				if not clear:
					continue
			var contact: HitContact = HitContact.new()
			contact.attacker_id = attacker_id
			contact.target_id = target.actor_id
			contact.hit_group = sweep.hit_group
			contact.sweep = sweep
			contact.region = best.def
			contact.point = best_point
			var motion: Vector3 = (capsule[1] - previous_capsule[1])
			contact.direction = motion.normalized() if motion.length_squared() > 0.000001 else (target.position - xform.origin).normalized()
			contact.substep = k
			contact.action_time = time
			contacts.append(contact)
			executor.hit_history.record(sweep.hit_group, target.actor_id, time)
			hit_this_call[target.actor_id] = true
		previous_capsule = capsule


# Whether cover lies between the attacker and the point touched. The path runs
# from the attacker's upright axis to the nearest part of the attack capsule (so
# a thrust whose tail reaches behind the attacker is not stopped by a wall back
# there), and on from there to the point.
static func _behind_cover(cover_check: Callable, target_id: StringName, xform: Transform3D, capsule: PackedVector3Array, point: Vector3) -> bool:
	var up: Vector3 = Vector3.UP * AXIS_HALF_HEIGHT
	var path: PackedVector3Array = CombatGeometry.closest_points_on_segments(xform.origin - up, xform.origin + up, capsule[0], capsule[1])
	var near_side: bool = cover_check.call(path[0], path[1], target_id)
	if not near_side:
		return true
	var far_side: bool = cover_check.call(path[1], point, target_id)
	return not far_side


static func _touch(sweep: SweptVolume, capsule: PackedVector3Array, _xform: Transform3D, hc: WorldCapsule) -> Array:
	# Returns [contact point, distance] or an empty array.
	if sweep.mode == SweptVolume.Mode.SHOCKWAVE:
		# The ring is encoded as centre (capsule[0]) and a point on its edge.
		var center: Vector3 = capsule[0]
		var ring_radius: float = capsule[0].distance_to(capsule[1])
		var ring_top: float = center.y + sweep.height
		if hc.lowest_point() > ring_top:
			return []
		var best_gap: float = INF
		var best_point: Vector3 = Vector3.ZERO
		for p: Vector3 in [hc.a, hc.b, (hc.a + hc.b) * 0.5]:
			var d: float = CombatGeometry.horizontal_distance(p, center)
			var gap: float = absf(d - ring_radius)
			if gap < best_gap:
				best_gap = gap
				best_point = p
		if best_gap <= sweep.radius + hc.radius:
			return [best_point, best_gap]
		return []
	var pts: PackedVector3Array = CombatGeometry.closest_points_on_segments(capsule[0], capsule[1], hc.a, hc.b)
	var dist: float = pts[0].distance_to(pts[1])
	if dist <= sweep.radius + hc.radius:
		return [(pts[0] + pts[1]) * 0.5, dist]
	return []
