class_name MountedWeapons
extends RefCounted
# The mounted weapons of one fight (S3.15d, D-31): where each is aimed, its
# reload, and the shots in the air. ArenaDevices owns one, keeps the ammo and
# decides who is mounted; it calls this after each combat step.
#
#   mount    set_mount(id, xform): the muzzle at rest in world space, -Z the
#            rest facing (the scene's ArenaDevice node). No mount, no shot.
#   aim      yaw (right) and pitch (up) in degrees from the rest facing, moved
#            by the stick at aim_speed_deg and clamped to the weapon's limits.
#            The weapon stays where it was left.
#   assist   a shot aimed within aim_assist_deg of an enemy's lock point
#            (SimFighter.aim_points) goes to the nearest such point in angle.
#   shot     flies straight at projectile_speed on the world's clock (slowed
#            with the bystanders during a cinematic lock, CombatSimulation
#            .lock_scale), swept along its path each step so it cannot pass
#            through anything thin. It stops at the first enemy it touches, at
#            a wall (CombatSimulation.los_check), at standing cover
#            (CombatSimulation.cover_check) or at max_range. Of the enemy's
#            capsules it reaches within PIERCE_DEPTH, the highest priority one
#            takes it, as with an attack's sweep (a weak point just under the
#            skin counts). An enemy that evades it or cannot be hurt is passed
#            through. DamageResolver.resolve_shot() does the damage.
#   reload   after the last shot, reload_time on the shooter's own clock.

# One result per enemy a shot reached (the scene hands it to CombatWorld).
signal shot_hit(result: HitResult)

# The path is tested in pieces this long at most, nearest first.
const PIECE: float = 0.25
# How far past the first capsule touched a higher-priority one still counts.
const PIERCE_DEPTH: float = 0.6
# Where aim_point() puts the aim when no lock point takes it.
const SIGHT_DISTANCE: float = 20.0
# A lock point this close to the muzzle is not aimed at.
const MIN_AIM_DISTANCE: float = 0.5
const EPSILON: float = 0.0001


class Shot:
	extends RefCounted
	var serial: int = 0
	var device_id: StringName = &""
	var team: int = 0
	var shooter: Combatant = null
	var weapon: MountedWeaponDef = null
	var position: Vector3 = Vector3.ZERO
	var previous_position: Vector3 = Vector3.ZERO
	var direction: Vector3 = Vector3.FORWARD
	var travelled: float = 0.0
	# Enemies it has passed through (id -> true).
	var passed: Dictionary = {}


var shots: Array[Shot] = []

# device_id -> Transform3D, orthonormal.
var _mounts: Dictionary = {}
# device_id -> Vector2 (x = yaw right, y = pitch up, degrees), and last step's.
var _aim: Dictionary = {}
var _aim_before: Dictionary = {}
# device_id -> seconds of reload left, and whose clock runs it.
var _reload: Dictionary = {}
var _loader: Dictionary = {}
var _serial: int = 0


# --- Mounts and aim -----------------------------------------------------------

func set_mount(device_id: StringName, muzzle: Transform3D) -> void:
	_mounts[device_id] = Transform3D(muzzle.basis.orthonormalized(), muzzle.origin)


func clear_mount(device_id: StringName) -> void:
	_mounts.erase(device_id)


func has_mount(device_id: StringName) -> bool:
	return _mounts.has(device_id)


func aim(device_id: StringName) -> Vector2:
	var value: Vector2 = _aim.get(device_id, Vector2.ZERO)
	return value


# The muzzle as aimed now: -Z along the shot. `alpha` below 1 blends from the
# last step's aim, for a camera between physics steps.
func aim_transform(device_id: StringName, alpha: float = 1.0) -> Transform3D:
	var rest: Transform3D = _mounts.get(device_id, Transform3D.IDENTITY)
	var now: Vector2 = aim(device_id)
	var before: Vector2 = _aim_before.get(device_id, now)
	var at: Vector2 = before.lerp(now, clampf(alpha, 0.0, 1.0))
	return Transform3D(aim_basis(rest.basis, at), rest.origin)


static func aim_basis(rest: Basis, degrees: Vector2) -> Basis:
	# A positive turn about +Y goes left, so yaw to the right is negative.
	return rest * Basis(Vector3.UP, -deg_to_rad(degrees.x)) * Basis(Vector3.RIGHT, deg_to_rad(degrees.y))


# Turns the weapon with the stick (x = right, y = up) for dt seconds.
func turn(device_id: StringName, weapon: MountedWeaponDef, stick: Vector2, dt: float) -> void:
	var s: Vector2 = stick.limit_length(1.0) * weapon.aim_speed_deg * maxf(dt, 0.0)
	var at: Vector2 = aim(device_id) + s
	_aim[device_id] = Vector2(clampf(at.x, -weapon.max_yaw_deg, weapon.max_yaw_deg), clampf(at.y, -weapon.max_pitch_deg, weapon.max_pitch_deg))


# Call once before the turns of a step.
func begin_step() -> void:
	_aim_before = _aim.duplicate()


# Where a shot fired now would be sent: {"direction": Vector3, "point":
# Vector3, "assisted": bool}. `point` is the lock point the assist chose, or
# SIGHT_DISTANCE along the aim.
func aim_point(sim: CombatSimulation, device_id: StringName, weapon: MountedWeaponDef, team: int) -> Dictionary:
	var muzzle: Transform3D = aim_transform(device_id)
	var forward: Vector3 = -muzzle.basis.z
	var out: Dictionary = {"direction": forward, "point": muzzle.origin + forward * SIGHT_DISTANCE, "assisted": false}
	if sim == null or weapon.aim_assist_deg <= 0.0:
		return out
	var best: float = deg_to_rad(weapon.aim_assist_deg)
	for f: SimFighter in sim.fighters:
		if f.team == team or f.combatant.is_dead() or not f.aim_points.is_valid():
			continue
		var points: Array[Vector3] = f.aim_points.call()
		for p: Vector3 in points:
			var to: Vector3 = p - muzzle.origin
			var distance: float = to.length()
			if distance < MIN_AIM_DISTANCE or distance > weapon.max_range:
				continue
			var angle: float = forward.angle_to(to)
			if angle <= best:
				best = angle
				out = {"direction": to / distance, "point": p, "assisted": true}
	return out


# --- Shots --------------------------------------------------------------------

# Sends one shot from the muzzle. The caller counts the ammo.
func fire(sim: CombatSimulation, device_id: StringName, weapon: MountedWeaponDef, shooter: SimFighter) -> Shot:
	if weapon == null or shooter == null or not has_mount(device_id):
		return null
	var sent: Dictionary = aim_point(sim, device_id, weapon, shooter.team)
	var shot: Shot = Shot.new()
	_serial += 1
	shot.serial = _serial
	shot.device_id = device_id
	shot.team = shooter.team
	shot.shooter = shooter.combatant
	shot.weapon = weapon
	shot.position = aim_transform(device_id).origin
	shot.previous_position = shot.position
	shot.direction = sent["direction"]
	shots.append(shot)
	return shot


func step_shots(sim: CombatSimulation) -> void:
	if sim == null or shots.is_empty():
		return
	var dt: float = sim.step_dt * sim.lock_scale
	var flying: Array[Shot] = []
	for shot: Shot in shots:
		if _advance(sim, shot, minf(shot.weapon.projectile_speed * dt, shot.weapon.max_range - shot.travelled)):
			flying.append(shot)
	shots = flying


func clear_shots() -> void:
	shots = []


# Moves a shot `distance` along its path. False when it is spent.
func _advance(sim: CombatSimulation, shot: Shot, distance: float) -> bool:
	var from: Vector3 = shot.position
	shot.previous_position = from
	if distance <= 0.0:
		return shot.travelled < shot.weapon.max_range - EPSILON
	var pieces: int = maxi(ceili(distance / PIECE), 1)
	var piece: Vector3 = shot.direction * (distance / float(pieces))
	for k: int in pieces:
		var a: Vector3 = from + piece * float(k)
		# Again after an enemy passed through: another may be in the same piece.
		var touched: Dictionary = _touch(sim, shot, a, a + piece)
		while not touched.is_empty():
			var point: Vector3 = touched["point"]
			if not _clear(sim, from, point):
				return false
			var victim: SimFighter = touched["victim"]
			var capsule: WorldCapsule = touched["capsule"]
			var r: HitResult = DamageResolver.resolve_shot(shot.shooter, victim.combatant, shot.weapon, capsule.def, point, shot.direction)
			shot_hit.emit(r)
			if r.outcome != HitResult.Outcome.EVADED and r.outcome != HitResult.Outcome.IGNORED:
				shot.position = point
				return false
			shot.passed[victim.id] = true
			touched = _touch(sim, shot, a, a + piece)
	var to: Vector3 = from + shot.direction * distance
	if not _clear(sim, from, to):
		return false
	shot.position = to
	shot.travelled += distance
	return shot.travelled < shot.weapon.max_range - EPSILON


# True when nothing stops the shot between `from` and `to`: no wall (los_check,
# which in a scene also sees a cover's body) and no standing cover
# (cover_check, S3.F2: the one that stops shots in a headless fight). A shot
# never damages a breakable cover; it is only stopped by it.
func _clear(sim: CombatSimulation, from: Vector3, to: Vector3) -> bool:
	if sim.los_check.is_valid():
		var in_sight: bool = sim.los_check.call(from, to)
		if not in_sight:
			return false
	if sim.cover_check.is_valid():
		var uncovered: bool = sim.cover_check.call(from, to, &"")
		if not uncovered:
			return false
	return true


# The enemy the piece a-b reaches first, and its capsule that takes the shot:
# {"victim": SimFighter, "capsule": WorldCapsule, "point": Vector3}, or empty.
func _touch(sim: CombatSimulation, shot: Shot, a: Vector3, b: Vector3) -> Dictionary:
	var victim: SimFighter = null
	var capsules: Array[WorldCapsule] = []
	var nearest: float = INF
	for f: SimFighter in sim.fighters:
		if f.team == shot.team or f.combatant.is_dead() or shot.passed.has(f.id):
			continue
		var own: Array[WorldCapsule] = f.hurt_target().capsules
		for capsule: WorldCapsule in own:
			var along: float = _along(shot, a, b, capsule)
			if along < nearest:
				nearest = along
				victim = f
				capsules = own
	if victim == null:
		return {}
	var deeper: Vector3 = a + shot.direction * maxf(PIERCE_DEPTH, a.distance_to(b))
	var best: WorldCapsule = null
	var best_priority: int = 0
	var best_along: float = INF
	for capsule: WorldCapsule in capsules:
		var along: float = _along(shot, a, deeper, capsule)
		if along == INF:
			continue
		var priority: int = capsule.def.priority if capsule.def != null else 0
		if best == null or priority > best_priority or (priority == best_priority and along < best_along):
			best = capsule
			best_priority = priority
			best_along = along
	if best == null:
		return {}
	return {"victim": victim, "capsule": best, "point": a + shot.direction * maxf(best_along, 0.0)}


# How far past `a` the segment a-b comes closest to a capsule it touches, or
# INF when it misses.
func _along(shot: Shot, a: Vector3, b: Vector3, capsule: WorldCapsule) -> float:
	var pts: PackedVector3Array = CombatGeometry.closest_points_on_segments(a, b, capsule.a, capsule.b)
	if pts[0].distance_to(pts[1]) > capsule.radius + shot.weapon.projectile_radius:
		return INF
	return (pts[0] - a).dot(shot.direction)


# --- Reload -------------------------------------------------------------------

func start_reload(device_id: StringName, seconds: float, user_id: StringName) -> void:
	_reload[device_id] = maxf(seconds, 0.0)
	_loader[device_id] = user_id


func stop_reload(device_id: StringName) -> void:
	_reload.erase(device_id)
	_loader.erase(device_id)


func is_reloading(device_id: StringName) -> bool:
	return _reload.has(device_id)


func reload_left(device_id: StringName) -> float:
	var left: float = _reload.get(device_id, 0.0)
	return left


# Runs a reload on its loader's scaled dt (the world's when the loader is gone).
# True when it has just finished.
func step_reload(sim: CombatSimulation, device_id: StringName) -> bool:
	if sim == null or not _reload.has(device_id):
		return false
	var loader: SimFighter = sim.get_fighter(StringName(str(_loader.get(device_id, ""))))
	var dt: float = loader.scaled_dt if loader != null else sim.step_dt * sim.lock_scale
	var left: float = reload_left(device_id) - dt
	if left > EPSILON:
		_reload[device_id] = left
		return false
	stop_reload(device_id)
	return true


# A restored fight: weapons at rest, nothing in the air, no reload running.
func reset() -> void:
	clear_shots()
	_aim.clear()
	_aim_before.clear()
	_reload.clear()
	_loader.clear()
