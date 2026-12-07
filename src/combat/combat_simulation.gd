class_name CombatSimulation
extends RefCounted
# The fixed-order combat step (D-03, D-04), shared by the scene layer
# (CombatWorld) and headless tests. Each step:
#   1. every brain thinks (in registration order),
#   2. every fighter's clock and action advance, then it turns and moves,
#   3. kinematic fighters are pushed apart (not while climbing, S3.13b),
#   4. every attacking fighter's live hit volumes are tested against the
#      others and each contact is resolved.
# Given the same fighters, brains and seeds, results are identical every run.

signal hit_resolved(result: HitResult)

var fighters: Array[SimFighter] = []
# los_check(from: Vector3, to: Vector3) -> bool, true when the line is clear.
var los_check: Callable = Callable()
# cover_check(from: Vector3, to: Vector3, target_id: StringName) -> bool, true
# when no arena cover lies on the segment (ArenaDevices.cover_clear, set by the
# encounter). No attack reaches a fighter through cover.
var cover_check: Callable = Callable()
var time: float = 0.0
var tick_index: int = 0
# The dt of the running step, for things that move outside the fighters'
# clocks (a mounted weapon's shots, S3.15d).
var step_dt: float = 0.0
# How fast those things run: the special runner lowers it with the bystanders
# during a cinematic lock (TD §5) and puts it back to 1 at the exit.
var lock_scale: float = 1.0


func add(fighter: SimFighter) -> void:
	if fighter != null and not fighters.has(fighter):
		fighters.append(fighter)


func remove(fighter_id: StringName) -> void:
	for i: int in range(fighters.size() - 1, -1, -1):
		if fighters[i].id == fighter_id:
			fighters.remove_at(i)


func get_fighter(fighter_id: StringName) -> SimFighter:
	for f: SimFighter in fighters:
		if f.id == fighter_id:
			return f
	return null


func enemies_of(fighter: SimFighter) -> Array[SimFighter]:
	var out: Array[SimFighter] = []
	for f: SimFighter in fighters:
		if f != fighter and f.team != fighter.team and not f.combatant.is_dead():
			out.append(f)
	return out


func nearest_enemy(fighter: SimFighter) -> SimFighter:
	var best: SimFighter = null
	var best_d: float = INF
	for f: SimFighter in enemies_of(fighter):
		var d: float = fighter.distance_to(f)
		if d < best_d:
			best_d = d
			best = f
	return best


func step(dt: float) -> Array[HitResult]:
	tick_index += 1
	time += dt
	step_dt = dt
	for f: SimFighter in fighters:
		if f.brain != null:
			f.brain.think(f, self, dt)
	for f: SimFighter in fighters:
		f.xform_prev = f.xform
		f.scaled_dt = f.combatant.tick(dt)
		_turn(f)
		_move(f, dt)
	_push_apart()
	var results: Array[HitResult] = []
	for f: SimFighter in fighters:
		_resolve_attacks(f, results)
	return results


func _turn(f: SimFighter) -> void:
	if f.clinging or f.scaled_dt <= 0.0 or f.desired_facing.length_squared() < 0.000001:
		return
	var c: Combatant = f.combatant
	if c.is_dead() or c.is_stunned():
		return
	var rate: float = f.turn_speed_deg
	if c.executor.is_running():
		rate = c.executor.state.max_turn_rate_deg
		if rate < 0.0:
			return
	f.rotate_towards(f.desired_facing, deg_to_rad(rate) * f.scaled_dt)


func _planned_velocity(f: SimFighter) -> Vector3:
	var c: Combatant = f.combatant
	var v: Vector3 = Vector3.ZERO
	if f.clinging:
		# Its crawler places it on the wall or ceiling (S3.F3e).
		return v
	if not c.is_dead() and not c.is_stunned():
		var ex: ActionExecutor = c.executor
		if ex.is_running():
			if ex.action.moves_at(ex.time):
				v = f.action_direction * ex.action.move_speed
			var warped: Dictionary = _warp(f, ex)
			if bool(warped["active"]):
				v = warped["velocity"]
		else:
			v = f.velocity
	v.y = 0.0
	v += f.knockback_velocity
	if f.hovering and not c.is_dead() and not c.is_stunned():
		v.y = f.vertical_velocity
	return v


func _warp(f: SimFighter, ex: ActionExecutor) -> Dictionary:
	# Motion warping (D-13): replaces the action's own movement inside its
	# warp window and turns the fighter toward the target.
	# Keyed by the run, not the resource: the same lunge repeated straight
	# away (or cancelled into itself) gets its full warp distance again.
	if ex.run_serial != f.warp_run:
		f.warp_run = ex.run_serial
		f.warp_travelled = 0.0
	var window: WarpWindow = ex.state.warp
	if window == null:
		return {"active": false}
	var target: SimFighter = get_fighter(f.warp_target_id) if f.warp_target_id != &"" else nearest_enemy(f)
	if target == null:
		return {"active": false}
	var result: Dictionary = MotionWarp.velocity(f.position(), f.forward(), target.position(), window, ex.time, f.warp_travelled)
	if bool(result["active"]):
		var vel: Vector3 = result["velocity"]
		f.warp_travelled += vel.length() * f.scaled_dt
		if window.align_rotation:
			f.face(result["direction"])
			f.action_direction = f.forward()
	return result


func _move(f: SimFighter, dt: float) -> void:
	var v: Vector3 = _planned_velocity(f)
	if f.mover.is_valid():
		f.mover.call(f, v, f.scaled_dt, dt)
	else:
		f.xform.origin += v * f.scaled_dt
	f.decay_knockback(f.scaled_dt)


func _push_apart() -> void:
	# Only for fighters without a physics body; bodies collide on their own.
	for i: int in fighters.size():
		var a: SimFighter = fighters[i]
		if a.mover.is_valid() or a.combatant.is_dead() or a.climbing:
			continue
		for j: int in range(i + 1, fighters.size()):
			var b: SimFighter = fighters[j]
			if b.mover.is_valid() or b.combatant.is_dead() or b.climbing:
				continue
			var d: Vector3 = b.position() - a.position()
			d.y = 0.0
			var dist: float = d.length()
			var min_dist: float = a.radius + b.radius
			if dist >= min_dist:
				continue
			var push: Vector3 = (d / dist if dist > 0.0001 else Vector3.RIGHT) * (min_dist - dist) * 0.5
			a.xform.origin -= push
			b.xform.origin += push


func _resolve_attacks(f: SimFighter, results: Array[HitResult]) -> void:
	# The body's executor first, then each arm group's (S2.3).
	_resolve_executor(f, f.combatant.executor, &"", results)
	for key: Variant in f.combatant.arm_executors.keys():
		var arm: ActionExecutor = f.combatant.arm_executors[key]
		_resolve_executor(f, arm, StringName(str(key)), results)


func _resolve_executor(f: SimFighter, ex: ActionExecutor, arm_group: StringName, results: Array[HitResult]) -> void:
	# A frozen fighter did not advance this step; testing again would repeat
	# last step's contacts.
	if f.scaled_dt <= 0.0 or not ex.is_running() or f.combatant.is_dead():
		return
	if ex.live_hit_groups().is_empty():
		return
	var action: ActionDefinition = ex.action
	var targets: Array[HurtTarget] = []
	for other: SimFighter in fighters:
		if other != f and not other.combatant.is_dead():
			targets.append(other.hurt_target())
	var contacts: Array[HitContact] = HitDetector.detect(f.id, f.team, ex, f.xform_prev, f.xform, targets, f.socket_lookup, los_check, cover_check)
	for contact: HitContact in contacts:
		var victim: SimFighter = get_fighter(contact.target_id)
		if victim == null:
			continue
		var ctx: HitContext = HitContext.new()
		ctx.attacker_position = f.position()
		ctx.defender_position = victim.position()
		ctx.defender_forward = victim.forward()
		var r: HitResult = DamageResolver.resolve(f.combatant, victim.combatant, action, contact, ctx, ex)
		r.arm_group = arm_group
		if r.knockback.length_squared() > 0.0:
			victim.add_knockback(r.knockback)
		results.append(r)
		hit_resolved.emit(r)
