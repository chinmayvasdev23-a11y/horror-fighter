class_name ClimbCoordinator
extends RefCounted
# Climbing in the combat step (S3.13b, simulation half; D-30). One per fight.
# The owner registers climbable bodies (a boss's climb zones and a provider of
# their world transforms) and climbers (a SimFighter and the ClimbIntent its
# brain fills), then calls step(dt) after every CombatSimulation.step().
#
# Each step, for each climber:
#   - not climbing: a grab request attaches to the nearest zone face within
#     `reach` (any registered body but the climber's own);
#   - climbing: a jump request with the stick toward a linked zone jumps
#     there, a jump with the stick released lets go; otherwise the stick moves
#     the climber on the face (ClimbState.step on the climber's own clock,
#     so hit-stop and slow motion apply). The climber is then placed on the
#     face from the zone's current world transform, so it rides the body;
#   - after a fall (grip gone, shaken off, let go, body gone) a body without
#     a mover drops to `floor_height` under `fall_gravity`; a scene body falls
#     under its own physics (the mover's gravity) until the owner reports it
#     with landed(). A falling climber cannot grab;
#   - on the ground, grip comes back at `ground_regain` per second (grip is
#     kept between zones and across a jump off, so it does not refill in the
#     air).
# SHAKE_OFF windows of a registered BossBrain's motion track shake every
# climber on that body; `shake_body()` does the same for other sources. The
# brain's `player_climbing` is kept true while anyone climbs its body, which
# feeds MoveContext and BranchContext.
#
# Scene side (S3.13c): bodies are placed after the boss's skeleton update and
# reset their physics interpolation on attached and detached.

enum DetachReason { FELL_STAMINA, SHAKEN_OFF, LET_GO, BODY_GONE }

signal attached(climber_id: StringName, owner_id: StringName, zone_id: StringName)
signal detached(climber_id: StringName, owner_id: StringName, reason: DetachReason)
signal jumped(climber_id: StringName, owner_id: StringName, from_zone: StringName, to_zone: StringName)

# Provisional numbers (S3.10 and S3.11 tune them), in metres and seconds.
var reach: float = 1.5
var fall_gravity: float = 9.8
var floor_height: float = 0.0
# Grip regained per second while standing (not climbing, not falling).
var ground_regain: float = 40.0

# owner_id -> _Body
var _bodies: Dictionary = {}
# climber_id -> _Climber, in registration order (Dictionary keeps it).
var _climbers: Dictionary = {}


class _Body:
	extends RefCounted
	var owner_id: StringName = &""
	var zones: Array[ClimbZoneDef] = []
	# zone_world(zone_id: StringName) -> Transform3D
	var zone_world: Callable = Callable()
	var fighter: SimFighter = null
	var brain: BossBrain = null


class _Climber:
	extends RefCounted
	var fighter: SimFighter = null
	var intent: ClimbIntent = null
	var state: ClimbState = null
	var owner_id: StringName = &""
	var falling: bool = false
	var fall_speed: float = 0.0


# `zone_world(zone_id) -> Transform3D` gives a zone's world transform now
# (CombatActor.climb_zone_world in a scene). `body` lets the coordinator see
# the owner die; `brain` (optional) gets player_climbing and sends its SHAKE_OFF
# windows here.
func add_body(owner_id: StringName, zones: Array[ClimbZoneDef], zone_world: Callable, body: SimFighter = null, brain: BossBrain = null) -> void:
	remove_body(owner_id)
	var b: _Body = _Body.new()
	b.owner_id = owner_id
	b.zones = zones
	b.zone_world = zone_world
	b.fighter = body
	b.brain = brain
	if brain != null:
		brain.track_window.connect(_on_track_window.bind(owner_id))
	_bodies[owner_id] = b


func remove_body(owner_id: StringName) -> void:
	if not _bodies.has(owner_id):
		return
	var b: _Body = _bodies[owner_id]
	if b.brain != null:
		b.brain.player_climbing = false
		for conn: Dictionary in b.brain.track_window.get_connections():
			var cb: Callable = conn["callable"]
			if cb.get_object() == self:
				b.brain.track_window.disconnect(cb)
	_bodies.erase(owner_id)
	for c: _Climber in _climbers.values():
		if c.owner_id == owner_id and c.state.is_climbing():
			_detach(c, DetachReason.BODY_GONE)


func add_climber(fighter: SimFighter, intent: ClimbIntent, state: ClimbState = null) -> void:
	var c: _Climber = _Climber.new()
	c.fighter = fighter
	c.intent = intent
	c.state = state if state != null else ClimbState.new()
	_climbers[fighter.id] = c
	_publish(c)


func remove_climber(climber_id: StringName) -> void:
	_climbers.erase(climber_id)


func climb_state(climber_id: StringName) -> ClimbState:
	if not _climbers.has(climber_id):
		return null
	var c: _Climber = _climbers[climber_id]
	return c.state


# The body the climber is on, or empty.
func climbed_body(climber_id: StringName) -> StringName:
	if not _climbers.has(climber_id):
		return &""
	var c: _Climber = _climbers[climber_id]
	return c.owner_id if c.state.is_climbing() else &""


func is_falling(climber_id: StringName) -> bool:
	if not _climbers.has(climber_id):
		return false
	var c: _Climber = _climbers[climber_id]
	return c.falling


# World transform of the zone a climber holds (for CameraRig.set_climb_frame).
func climbed_zone_world(climber_id: StringName) -> Transform3D:
	if not _climbers.has(climber_id):
		return Transform3D.IDENTITY
	var c: _Climber = _climbers[climber_id]
	if not c.state.is_climbing() or not _bodies.has(c.owner_id):
		return Transform3D.IDENTITY
	var b: _Body = _bodies[c.owner_id]
	return b.zone_world.call(c.state.zone.zone_id)


# A scene climber's body is on the floor again after a fall (CombatWorld
# calls it). Kinematic climbers land on their own at `floor_height`.
func landed(climber_id: StringName) -> void:
	if not _climbers.has(climber_id):
		return
	var c: _Climber = _climbers[climber_id]
	if c.fighter.mover.is_valid():
		c.falling = false
		c.fall_speed = 0.0


# Lets a climber go from outside the climb (S3.9: the fight is moving to
# another arena). Nothing happens when they are not climbing.
func drop(climber_id: StringName) -> void:
	var c: _Climber = _climbers.get(climber_id, null)
	if c != null and c.state.is_climbing():
		_detach(c, DetachReason.LET_GO)
		_publish(c)


# Shakes every climber on `owner_id` (a SHAKE_OFF window, or a shake-off move).
# A climber in a cinematic is not shaken (S3.7c).
func shake_body(owner_id: StringName, strength: float) -> void:
	for c: _Climber in _climbers.values():
		if c.owner_id != owner_id or not c.state.is_climbing() or c.fighter.combatant.in_cinematic:
			continue
		if c.state.shake(strength) == ClimbState.Result.SHAKEN_OFF:
			_detach(c, DetachReason.SHAKEN_OFF)
		_publish(c)


func step(_dt: float) -> void:
	for c: _Climber in _climbers.values():
		_step_climber(c)
		c.intent.clear_requests()
		_publish(c)
	for b: _Body in _bodies.values():
		if b.brain != null:
			b.brain.player_climbing = _anyone_on(b.owner_id)


func _step_climber(c: _Climber) -> void:
	var f: SimFighter = c.fighter
	var sdt: float = f.scaled_dt
	if c.state.is_climbing():
		var b: _Body = _bodies.get(c.owner_id, null)
		if f.combatant.is_dead() or b == null or (b.fighter != null and b.fighter.combatant.is_dead()):
			_detach(c, DetachReason.BODY_GONE)
		elif c.intent.jump and _free(f):
			_jump(c, b)
		else:
			# Stabbing or stunned: hold on without moving (grip still drains).
			# In a cinematic (a special from the climb, S3.7c) grip holds too,
			# so the lock never ends with the climber falling mid-sequence.
			var move: Vector2 = c.intent.move if _free(f) else Vector2.ZERO
			if sdt > 0.0 and not f.combatant.in_cinematic and c.state.step(move, sdt) == ClimbState.Result.FELL_STAMINA:
				_detach(c, DetachReason.FELL_STAMINA)
		if c.state.is_climbing():
			_place(c)
	elif not c.falling:
		c.state.regain(ground_regain * sdt)
		if c.intent.grab and _free(f):
			_try_grab(c)
	if c.falling:
		_fall(c, sdt)


func _free(f: SimFighter) -> bool:
	return f.combatant.can_act() and not f.combatant.executor.is_running()


func _try_grab(c: _Climber) -> void:
	var here: Vector3 = c.fighter.position()
	var best_d: float = reach
	var best_body: _Body = null
	var best_zone: ClimbZoneDef = null
	for b: _Body in _bodies.values():
		if b.owner_id == c.fighter.id or (b.fighter != null and b.fighter.combatant.is_dead()):
			continue
		for z: ClimbZoneDef in b.zones:
			if z == null:
				continue
			var d: float = here.distance_to(_face_point(z, b.zone_world.call(z.zone_id), here))
			if d <= best_d:
				best_d = d
				best_body = b
				best_zone = z
	if best_zone == null:
		return
	c.state.attach(best_zone, best_body.zone_world.call(best_zone.zone_id), here)
	c.owner_id = best_body.owner_id
	c.fighter.velocity = Vector3.ZERO
	c.fighter.knockback_velocity = Vector3.ZERO
	_place(c)
	attached.emit(c.fighter.id, c.owner_id, best_zone.zone_id)


# The jump goes to the linked zone whose face lies most in the stick's
# direction (in the current zone's plane). With the stick released, a jump
# lets go.
func _jump(c: _Climber, b: _Body) -> void:
	var from_zone: ClimbZoneDef = c.state.zone
	var from_world: Transform3D = b.zone_world.call(from_zone.zone_id)
	if c.intent.move.length_squared() < 0.04:
		_detach(c, DetachReason.LET_GO)
		return
	var here: Vector3 = c.state.world_transform(from_world).origin
	var dir: Vector3 = (from_world.basis.orthonormalized() * Vector3(c.intent.move.x, c.intent.move.y, 0.0)).normalized()
	var best_score: float = 0.25
	var best: ClimbZoneDef = null
	for z: ClimbZoneDef in b.zones:
		if z == null or not c.state.can_jump_to(z):
			continue
		var to_point: Vector3 = _face_point(z, b.zone_world.call(z.zone_id), here) - here
		var dist: float = to_point.length()
		if dist < 0.0001:
			continue
		var score: float = to_point.normalized().dot(dir)
		if score > best_score:
			best_score = score
			best = z
	if best == null:
		return
	if c.state.jump_to(best, from_world, b.zone_world.call(best.zone_id)):
		_place(c)
		jumped.emit(c.fighter.id, c.owner_id, from_zone.zone_id, best.zone_id)


func _place(c: _Climber) -> void:
	var b: _Body = _bodies[c.owner_id]
	c.fighter.xform = c.state.world_transform(b.zone_world.call(c.state.zone.zone_id))
	c.fighter.velocity = Vector3.ZERO
	c.fighter.knockback_velocity = Vector3.ZERO


func _detach(c: _Climber, reason: DetachReason) -> void:
	var owner_id: StringName = c.owner_id
	if c.state.is_climbing():
		c.state.detach()
	c.owner_id = &""
	# Stand upright again, keeping the heading.
	c.fighter.face(c.fighter.forward())
	c.falling = true
	c.fall_speed = 0.0
	detached.emit(c.fighter.id, owner_id, reason)


func _fall(c: _Climber, sdt: float) -> void:
	var f: SimFighter = c.fighter
	if f.mover.is_valid():
		# A scene body falls under its own physics; the owner calls landed().
		return
	c.fall_speed += fall_gravity * sdt
	f.xform.origin.y -= c.fall_speed * sdt
	if f.xform.origin.y <= floor_height:
		f.xform.origin.y = floor_height
		c.falling = false
		c.fall_speed = 0.0


func _publish(c: _Climber) -> void:
	var climbing: bool = c.state.is_climbing()
	c.fighter.climbing = climbing
	c.intent.climbing = climbing
	c.intent.resting = climbing and c.state.zone.rest_spot and c.intent.move.is_zero_approx()
	c.intent.grip_fraction = c.state.grip_fraction()


func _anyone_on(owner_id: StringName) -> bool:
	for c: _Climber in _climbers.values():
		if c.owner_id == owner_id and c.state.is_climbing():
			return true
	return false


func _on_track_window(window: MotionWindowDef, entered: bool, owner_id: StringName) -> void:
	if entered and window != null and window.kind == MotionWindowDef.Kind.SHAKE_OFF:
		shake_body(owner_id, window.shake_strength)


# The point of `z`'s climbing face (+Z) nearest `world_point`.
static func _face_point(z: ClimbZoneDef, zone_world: Transform3D, world_point: Vector3) -> Vector3:
	var p: Vector3 = zone_world.affine_inverse() * world_point
	var he: Vector3 = z.half_extents
	var local: Vector3 = Vector3(clampf(p.x, -he.x, he.x), clampf(p.y, -he.y, he.y), he.z)
	return zone_world * local
