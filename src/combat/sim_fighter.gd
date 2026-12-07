class_name SimFighter
extends RefCounted
# A fighter inside CombatSimulation: combat logic plus a transform.
# Scene nodes copy their transform in before each step and move their body in
# the mover callback (CombatActor); headless tests use the built-in kinematic
# movement. Forward is -Z of the basis.

const KNOCKBACK_HALF_LIFE: float = 0.08

var id: StringName = &""
var team: int = 0
var combatant: Combatant
var brain: FighterBrain
var xform: Transform3D = Transform3D.IDENTITY
var xform_prev: Transform3D = Transform3D.IDENTITY
var hurt_defs: Array[HurtCapsuleDef] = []
var radius: float = 0.4
var turn_speed_deg: float = 720.0

# Set by the brain each tick.
var velocity: Vector3 = Vector3.ZERO
var desired_facing: Vector3 = Vector3.ZERO
# Direction the running action moves along, chosen when it starts.
var action_direction: Vector3 = Vector3.FORWARD
var knockback_velocity: Vector3 = Vector3.ZERO
var scaled_dt: float = 0.0
# Floating bodies (D-34): a hovering fighter ignores gravity, and the brain
# moves it up or down with vertical_velocity (m/s). A stagger leaves it where
# it is; a scene body falls again when it dies.
var hovering: bool = false
var vertical_velocity: float = 0.0
# Motion warping (D-13): the target to warp toward (empty = nearest enemy)
# and the warped distance travelled by the running action.
var warp_target_id: StringName = &""
var warp_travelled: float = 0.0
# ActionExecutor.run_serial of the run warp_travelled belongs to.
var warp_run: int = -1
# Set by the ClimbCoordinator (S3.13b) while this fighter holds a climb zone:
# it is placed on the zone after each step and is not pushed apart from the
# body it climbs.
var climbing: bool = false
# Set by whoever owns a crawling body (EncounterPresenter with a
# SurfaceCrawlerDriver, S3.F3e) while it holds a wall or ceiling: the
# simulation neither moves nor turns it, and a boss brain picks only its
# vs_overhead moves and never walks.
var clinging: bool = false

# mover(fighter: SimFighter, velocity: Vector3, scaled_dt: float, real_dt: float)
# moves a scene body and writes the result back to xform. Empty = kinematic.
var mover: Callable = Callable()
# socket_lookup(socket: StringName, alpha: float) -> Vector3, for SOCKETS sweeps.
var socket_lookup: Callable = Callable()
# hurt_provider() -> Array[WorldCapsule]: bone-attached hurt capsules. Empty =
# root-only capsules from hurt_defs.
var hurt_provider: Callable = Callable()
# aim_points() -> Array[Vector3]: the enabled lock points in world space, for a
# mounted weapon's aim assist (S3.15d). Empty = no assist on this fighter.
var aim_points: Callable = Callable()


func _init(fighter_id: StringName = &"fighter", team_index: int = 0, logic: Combatant = null) -> void:
	id = fighter_id
	team = team_index
	combatant = logic if logic != null else Combatant.new(fighter_id, null, team_index)


func position() -> Vector3:
	return xform.origin


func forward() -> Vector3:
	var f: Vector3 = -xform.basis.z
	f.y = 0.0
	if f.length_squared() < 0.000001:
		return Vector3.FORWARD
	return f.normalized()


func set_position(p: Vector3) -> void:
	xform.origin = p


func face(direction: Vector3) -> void:
	# Turns instantly to face a horizontal direction.
	var d: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if d.length_squared() < 0.000001:
		return
	xform.basis = Basis.looking_at(d.normalized(), Vector3.UP)


func rotate_towards(direction: Vector3, max_radians: float) -> void:
	var d: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if d.length_squared() < 0.000001 or max_radians <= 0.0:
		return
	var angle: float = forward().signed_angle_to(d.normalized(), Vector3.UP)
	var step: float = clampf(angle, -max_radians, max_radians)
	xform.basis = (Basis(Vector3.UP, step) * xform.basis).orthonormalized()


func direction_to(other: SimFighter) -> Vector3:
	var d: Vector3 = other.position() - position()
	d.y = 0.0
	return d.normalized() if d.length_squared() > 0.000001 else forward()


func distance_to(other: SimFighter) -> float:
	return CombatGeometry.horizontal_distance(position(), other.position())


func hurt_target() -> HurtTarget:
	# Capsules of broken parts that turn off on break are left out (S2.6).
	var t: HurtTarget = HurtTarget.new(id, team)
	if hurt_provider.is_valid():
		t.position = xform.origin
		var provided: Array[WorldCapsule] = hurt_provider.call()
		if combatant.parts.is_empty():
			t.capsules = provided
		else:
			for wc: WorldCapsule in provided:
				if combatant.parts.capsule_enabled(wc.def):
					t.capsules.append(wc)
		return t
	t.set_from_defs(hurt_defs, xform)
	if not combatant.parts.is_empty():
		for i: int in range(t.capsules.size() - 1, -1, -1):
			if not combatant.parts.capsule_enabled(t.capsules[i].def):
				t.capsules.remove_at(i)
	return t


func add_knockback(displacement: Vector3) -> void:
	# An exponentially decaying push that travels `displacement` in total.
	var lam: float = log(2.0) / KNOCKBACK_HALF_LIFE
	knockback_velocity += displacement * lam


func decay_knockback(dt: float) -> void:
	var lam: float = log(2.0) / KNOCKBACK_HALF_LIFE
	knockback_velocity *= exp(-lam * dt)
	if knockback_velocity.length_squared() < 0.0001:
		knockback_velocity = Vector3.ZERO
