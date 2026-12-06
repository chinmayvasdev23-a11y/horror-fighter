class_name CombatActor
extends Node
# Connects a scene body to the combat simulation (technical design §7).
# Make it a child of a CharacterBody3D (moved with move_and_slide and
# gravity) or of a plain Node3D (moved directly). It registers with the
# CombatWorld in the scene, which steps every actor in a fixed order.
# The brain (player input, scripted dummy or boss AI) is assigned in code:
# actor.fighter.brain = ...
# Version 2 (D-29, D-30, D-34): lock points follow skeleton bones when the
# socket names one, honour enabled_phases and broken parts, and carry their
# priority; climb zones resolve to world transforms on the animated body;
# breakable parts get their own HP pools. external_motion hands the body to
# another mover (surface crawling, motion tracks): the actor then reads the
# body's transform each step and neither moves it nor applies gravity.

# Emitted by CombatWorld, not by this class.
@warning_ignore("unused_signal")
signal hit_taken(result: HitResult)
@warning_ignore("unused_signal")
signal hit_dealt(result: HitResult)

@export var actor_id: StringName = &"actor"
@export var team: int = 0
@export var is_player: bool = false
@export var stats: CombatantStats
@export var hurt_capsules: Array[HurtCapsuleDef] = []
@export var lock_on_sockets: Array[LockOnSocket] = []
@export var parts: Array[BodyPartDef] = []
@export var climb_zones: Array[ClimbZoneDef] = []
# Socket name -> local offset, for rigs without a skeleton (placeholders).
@export var socket_offsets: Dictionary = {}
@export var gravity: float = 20.0
@export var body_radius: float = 0.4
@export var giant: bool = false
# Scale tier (D-29); the camera frames the lock by it (S3.14).
@export var scale_tier: BossDefinition.ScaleTier = BossDefinition.ScaleTier.S
# Optional Skeleton3D; when set, sockets and hurt capsules follow its bones.
@export var skeleton_path: NodePath
@export var external_motion: bool = false

var fighter: SimFighter
var body: Node3D
# Current boss phase; lock points filter on it. Copied from a BossBrain each
# step (S3.5); otherwise set by the encounter (S3.8).
var phase_index: int = 0

var _vertical_speed: float = 0.0
# The body's transform when the skeleton sockets were last sampled (S3.13b):
# climb zones follow the body's motion since then, so a climber rides a
# moving colossus without lagging a step behind its root.
var _sampled_root: Transform3D = Transform3D.IDENTITY
var _world: CombatWorld = null
var _sockets: SkeletonSockets = null


func _ready() -> void:
	body = get_parent() as Node3D
	var logic: Combatant = Combatant.new(actor_id, stats, team)
	logic.is_player = is_player
	logic.parts.setup(parts)
	fighter = SimFighter.new(actor_id, team, logic)
	fighter.hurt_defs = hurt_capsules
	fighter.radius = body_radius
	fighter.socket_lookup = _socket_position
	fighter.aim_points = _aim_points
	var skeleton: Skeleton3D = null
	if not skeleton_path.is_empty():
		skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	if skeleton != null:
		_sockets = SkeletonSockets.new()
		_sockets.bind(skeleton)
		fighter.socket_lookup = _skeleton_socket_position
		fighter.hurt_provider = _provide_hurt_capsules
	if body is CharacterBody3D:
		fighter.mover = _move_body
	if body != null:
		fighter.xform = body.global_transform
		fighter.xform_prev = fighter.xform
	_register.call_deferred()


func _exit_tree() -> void:
	if _world != null:
		_world.unregister(self)
		_world = null


func combatant() -> Combatant:
	return fighter.combatant if fighter != null else null


# Registers at once instead of at the deferred call, for code that needs the
# fighter in the simulation now (an encounter spawning its actors, S3.8).
func join(combat_world: CombatWorld) -> void:
	if combat_world == null or _world != null:
		return
	_world = combat_world
	_world.register(self)


func _register() -> void:
	# Already joined, or gone from the tree before the deferred call.
	if _world != null or not is_inside_tree():
		return
	_world = CombatWorld.find(self)
	if _world == null:
		push_warning("CombatActor %s found no CombatWorld in the scene" % actor_id)
		return
	_world.register(self)


func before_step() -> void:
	if body != null:
		fighter.xform = body.global_transform
	var boss_brain: BossBrain = fighter.brain as BossBrain
	if boss_brain != null:
		phase_index = boss_brain.phase_index
	if _sockets != null:
		_sockets.sample()
		_sampled_root = fighter.xform


func after_step() -> void:
	if body != null and not fighter.mover.is_valid() and (not external_motion or _on_root_track()):
		body.global_transform = fighter.xform


func teleport(where: Transform3D) -> void:
	fighter.xform = where
	fighter.xform_prev = where
	if body != null:
		body.global_transform = where
		body.reset_physics_interpolation()


func socket_world(socket: StringName) -> Vector3:
	# Authored offsets win (they name points such as "torso"); otherwise a bone
	# of that name; otherwise 1.2 m above the root.
	if socket_offsets.has(socket):
		var authored: Vector3 = socket_offsets[socket]
		return fighter.xform * authored
	if _sockets != null and _sockets.has_socket(socket):
		return _sockets.bone_transform(socket).origin
	return fighter.xform * Vector3(0.0, 1.2, 0.0)


func lock_points() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: LockOnSocket in lock_on_sockets:
		if s == null or not lock_point_enabled(s):
			continue
		out.append({"actor": self, "socket": s.socket, "position": socket_world(s.socket), "weight": s.weight, "lower_limb": s.lower_limb, "priority": s.priority, "part": s.part_id})
	if out.is_empty():
		out.append({"actor": self, "socket": &"", "position": socket_world(&""), "weight": 1.0, "lower_limb": false, "priority": 0, "part": &""})
	return out


func _aim_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for point: Dictionary in lock_points():
		var at: Vector3 = point["position"]
		out.append(at)
	return out


func lock_point_enabled(s: LockOnSocket) -> bool:
	if not s.enabled_in_phase(phase_index):
		return false
	if s.disable_when_broken and fighter != null and fighter.combatant.parts.is_broken(s.part_id):
		return false
	return true


# World transform of a climb zone (S3.13): its box centre and orientation on
# the animated bone. Identity-at-root when the zone or skeleton is missing.
func climb_zone_world(zone_id: StringName) -> Transform3D:
	for z: ClimbZoneDef in climb_zones:
		if z != null and z.zone_id == zone_id:
			if _sockets != null:
				return fighter.xform * _sampled_root.affine_inverse() * _sockets.zone_transform(z)
			return fighter.xform * z.local_transform()
	return fighter.xform


func sockets() -> SkeletonSockets:
	return _sockets


func _provide_hurt_capsules() -> Array[WorldCapsule]:
	return _sockets.world_capsules(hurt_capsules, fighter.xform)


func _skeleton_socket_position(socket: StringName, alpha: float) -> Vector3:
	# Bone names resolve through the skeleton; other names (authored
	# socket_offsets such as torso) keep the body-relative fallback.
	if _sockets != null and _sockets.has_socket(socket):
		return _sockets.lookup(socket, alpha)
	return _socket_position(socket, alpha)


func _socket_position(socket: StringName, alpha: float) -> Vector3:
	var offset: Vector3 = Vector3(0.0, 1.2, 0.0)
	if socket_offsets.has(socket):
		offset = socket_offsets[socket]
	return fighter.xform_prev.interpolate_with(fighter.xform, alpha) * offset


# Climbers (S3.13b): while climbing, the ClimbCoordinator places the body
# after the step (place_climber()); no gravity, no sliding.
func place_climber() -> void:
	if body != null:
		body.global_transform = fighter.xform


func _move_body(f: SimFighter, velocity: Vector3, scaled_dt: float, real_dt: float) -> void:
	if f.climbing:
		_vertical_speed = 0.0
		return
	if external_motion:
		_vertical_speed = 0.0
		if _on_root_track():
			# A boss motion track with a root path (S3.13b): the brain set the
			# transform, the body follows it.
			body.global_transform = f.xform
		else:
			f.xform = body.global_transform
		return
	var cb: CharacterBody3D = body as CharacterBody3D
	cb.global_basis = f.xform.basis
	var ratio: float = scaled_dt / real_dt if real_dt > 0.0 else 0.0
	if f.hovering and not f.combatant.is_dead():
		# Floating bodies (S3.2): no gravity, the brain sets the climb speed.
		_vertical_speed = velocity.y
	else:
		if cb.is_on_floor() and _vertical_speed < 0.0:
			_vertical_speed = 0.0
		_vertical_speed -= gravity * scaled_dt
	cb.velocity = Vector3(velocity.x * ratio, _vertical_speed * ratio, velocity.z * ratio)
	cb.move_and_slide()
	f.xform = cb.global_transform


func _on_root_track() -> bool:
	var boss_brain: BossBrain = fighter.brain as BossBrain
	if boss_brain == null or boss_brain.state != BossBrain.State.TRACK:
		return false
	var track: MotionTrackDef = boss_brain.track_player.track
	return track != null and track.root_path != null and track.root_path.point_count >= 2
