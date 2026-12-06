class_name PairCoordinator
extends Node
# Paired animation for a special's two fighters (S3.7e, technical design §8.5).
# It sits in the story layer beside the SpecialDirector (SpecialPresentation
# makes one) and only presents: where the pair stands during the lock is the
# SpecialRunner's (pair offset, lock point, climb).
#
#   contacts  while a lock is held, the attacker's weapon arm reaches with a
#             ContactArmIKModifier (two-bone IK) toward a socket of the victim (the lock point's
#             socket on a lock-point special, otherwise CONTACT_SOCKET), and
#             each fighter's head turns to the other with an AimModifier3D
#             (a BoneConstraint3D aimed at a target node). A fixed victim (a
#             colossus held by a lock point) gets no modifiers. Influence rises
#             over BLEND_IN and, at a normal end, falls over BLEND_OUT; on an
#             abort it drops to 0 at once and the modifiers go.
#   order     the modifiers go after the reaction layer and any leg IK, before
#             AngularLimitModifier and the uncanny layers (AGENTS.md).
#   exit      both fighters are put on valid floor: a ray down on the world
#             layer under where the sequence left them, or back where they
#             stood at the confirm when there is none. A fixed body and a
#             climber (it stays on its zone) are not moved. Then each is cut
#             into a recovery clip (dead blending absorbs the jump): on an
#             abort, RECOVERY_ABORT for both; at a normal end the victim takes
#             a stagger (stunned) or RECOVERY_VICTIM, and the attacker goes
#             back to its locomotion. A dead fighter falls as before.

const CONTACT_SOCKET: StringName = &"torso"
const LOOK_SOCKET: StringName = &"head"
const ARM_ROOT: String = "upper_arm_r"
const ARM_MIDDLE: String = "forearm_r"
const ARM_END: String = "hand_r"
const HEAD_BONE: String = "head"
const CONTACT_NAME: String = "PairContact"
const LOOK_NAME: String = "PairLook"
const BLEND_IN: float = 0.15
const BLEND_OUT: float = 0.15
# The floor ray starts this far above the fighter and reaches this far below.
const FLOOR_ABOVE: float = 1.0
const FLOOR_BELOW: float = 4.0
# Closer than this to the floor already: not moved (metres).
const FLOOR_TOLERANCE: float = 0.01
const RECOVERY_ABORT: StringName = AnimationDriver.CLIP_HIT_HEAVY
const RECOVERY_VICTIM: StringName = AnimationDriver.CLIP_HIT_HEAVY

var director: SpecialDirector = null

# One entry per fighter of the running lock: id -> _Pair.
var _pairs: Dictionary = {}
# Pairs fading out after a normal end.
var _fading: Array[_Pair] = []


class _Pair:
	var actor: CombatActor = null
	var skeleton: Skeleton3D = null
	var modifiers: Array[SkeletonModifier3D] = []
	# Target nodes the modifiers aim at, and the socket each follows on whom.
	var targets: Array[Node3D] = []
	var target_actor: Array[CombatActor] = []
	var target_socket: Array[StringName] = []
	var weight: float = 0.0
	var start: Transform3D = Transform3D.IDENTITY
	var fixed: bool = false


func bind(special_director: SpecialDirector) -> void:
	if special_director == null or special_director.runner == null:
		push_error("PairCoordinator.bind needs a SpecialDirector already bound to a world")
		return
	director = special_director
	director.runner.lock_started.connect(_on_lock_started)
	director.runner.lock_ended.connect(_on_lock_ended)


# The modifiers a fighter has from the running lock (tests and captures).
func modifiers_of(fighter_id: StringName) -> Array[SkeletonModifier3D]:
	var out: Array[SkeletonModifier3D] = []
	if _pairs.has(fighter_id):
		var p: _Pair = _pairs[fighter_id]
		out.assign(p.modifiers)
	return out


func weight_of(fighter_id: StringName) -> float:
	if not _pairs.has(fighter_id):
		return 0.0
	var p: _Pair = _pairs[fighter_id]
	return p.weight


func is_fading() -> bool:
	return not _fading.is_empty()


func _exit_tree() -> void:
	for key: Variant in _pairs.keys():
		_free_pair(_pairs[key])
	_pairs.clear()
	for p: _Pair in _fading:
		_free_pair(p)
	_fading.clear()


func _physics_process(delta: float) -> void:
	for key: Variant in _pairs.keys():
		var p: _Pair = _pairs[key]
		p.weight = minf(1.0, p.weight + delta / BLEND_IN)
		_apply(p)
	for i: int in range(_fading.size() - 1, -1, -1):
		var p: _Pair = _fading[i]
		p.weight = maxf(0.0, p.weight - delta / BLEND_OUT)
		_apply(p)
		if p.weight <= 0.0:
			_free_pair(p)
			_fading.remove_at(i)


func _apply(p: _Pair) -> void:
	for i: int in p.targets.size():
		var other: CombatActor = p.target_actor[i]
		if is_instance_valid(other) and is_instance_valid(p.targets[i]):
			p.targets[i].global_position = other.socket_world(p.target_socket[i])
	for m: SkeletonModifier3D in p.modifiers:
		if is_instance_valid(m):
			m.influence = p.weight


func _on_lock_started(attacker_id: StringName, victim_id: StringName, _sequence: CinematicSequence) -> void:
	_drop_all()
	var stage: SpecialStage = director.runner.stage
	var attacker: CombatActor = director.world.actor_by_id(attacker_id)
	var victim: CombatActor = director.world.actor_by_id(victim_id)
	if stage == null or attacker == null or victim == null:
		return
	var contact: StringName = stage.lock_point_socket if stage.lock_point_socket != &"" else CONTACT_SOCKET
	var a: _Pair = _new_pair(attacker, stage.is_fixed(attacker_id))
	_pairs[attacker_id] = a
	var v: _Pair = _new_pair(victim, stage.is_fixed(victim_id))
	_pairs[victim_id] = v
	if a.skeleton != null:
		_add_arm(a, victim, contact)
		_add_look(a, victim)
	if v.skeleton != null and not v.fixed:
		_add_look(v, attacker)
	_apply(a)
	_apply(v)


func _on_lock_ended(attacker_id: StringName, victim_id: StringName, reason: StringName) -> void:
	if not _pairs.has(attacker_id) or not _pairs.has(victim_id):
		return
	var a: _Pair = _pairs[attacker_id]
	var v: _Pair = _pairs[victim_id]
	_pairs.clear()
	var normal: bool = reason == Sequencer.COMPLETED or reason == SpecialRunner.END_NO_SEQUENCE
	for p: _Pair in [a, v]:
		if normal:
			_fading.append(p)
		else:
			# Reset at once: no contact survives an abort.
			p.weight = 0.0
			_apply(p)
			_free_pair(p)
		_to_floor(p)
	_recover(a, false, normal)
	_recover(v, true, normal)


func _new_pair(actor: CombatActor, fixed: bool) -> _Pair:
	var p: _Pair = _Pair.new()
	p.actor = actor
	p.fixed = fixed
	p.start = actor.fighter.xform
	if not fixed:
		p.skeleton = _skeleton_of(actor)
	return p


func _skeleton_of(actor: CombatActor) -> Skeleton3D:
	if actor.skeleton_path.is_empty():
		return null
	return actor.get_node_or_null(actor.skeleton_path) as Skeleton3D


func _add_arm(p: _Pair, other: CombatActor, socket: StringName) -> void:
	if p.skeleton.find_bone(ARM_ROOT) < 0 or p.skeleton.find_bone(ARM_MIDDLE) < 0 or p.skeleton.find_bone(ARM_END) < 0:
		return
	var ik: ContactArmIKModifier = ContactArmIKModifier.new()
	ik.name = CONTACT_NAME
	ik.influence = 0.0
	ik.root_bone = ARM_ROOT
	ik.middle_bone = ARM_MIDDLE
	ik.end_bone = ARM_END
	ik.target = _target(p, other, socket)
	_insert(p, ik)


func _add_look(p: _Pair, other: CombatActor) -> void:
	if p.skeleton.find_bone(HEAD_BONE) < 0:
		return
	var target: Node3D = _target(p, other, LOOK_SOCKET)
	var aim: AimModifier3D = AimModifier3D.new()
	aim.name = LOOK_NAME
	aim.influence = 0.0
	aim.setting_count = 1
	aim.set_apply_bone_name(0, HEAD_BONE)
	aim.set_reference_type(0, BoneConstraint3D.REFERENCE_TYPE_NODE)
	aim.set_forward_axis(0, SkeletonModifier3D.BONE_AXIS_MINUS_Z)
	_insert(p, aim)
	aim.set_reference_node(0, aim.get_path_to(target))


func _target(p: _Pair, other: CombatActor, socket: StringName) -> Node3D:
	var target: Node3D = Node3D.new()
	target.name = "PairTarget"
	add_child(target)
	target.global_position = other.socket_world(socket)
	p.targets.append(target)
	p.target_actor.append(other)
	p.target_socket.append(socket)
	return target


# After the reaction layer and leg IK, before the angular limit and the
# uncanny layers.
func _insert(p: _Pair, modifier: SkeletonModifier3D) -> void:
	var at: int = -1
	for child: Node in p.skeleton.get_children():
		if child is AngularLimitModifier or child is UncannyModifier:
			at = child.get_index()
			break
	p.skeleton.add_child(modifier)
	if at >= 0:
		p.skeleton.move_child(modifier, at)
	p.modifiers.append(modifier)


func _free_pair(p: _Pair) -> void:
	for m: SkeletonModifier3D in p.modifiers:
		if is_instance_valid(m):
			m.get_parent().remove_child(m)
			m.queue_free()
	p.modifiers.clear()
	for t: Node3D in p.targets:
		if is_instance_valid(t):
			remove_child(t)
			t.queue_free()
	p.targets.clear()
	p.target_actor.clear()
	p.target_socket.clear()


func _drop_all() -> void:
	for key: Variant in _pairs.keys():
		_free_pair(_pairs[key])
	_pairs.clear()


func _climbing(actor: CombatActor) -> bool:
	var climb: ClimbCoordinator = director.world.climbing
	return climb != null and climb.climbed_body(actor.actor_id) != &""


# Valid floor under the fighter, or back where it stood at the confirm.
func _to_floor(p: _Pair) -> void:
	var actor: CombatActor = p.actor
	if p.fixed or not is_instance_valid(actor) or actor.body == null or _climbing(actor):
		return
	var at: Transform3D = actor.fighter.xform
	var floor_y: Variant = _floor_under(actor, at.origin)
	if floor_y == null:
		floor_y = _floor_under(actor, p.start.origin)
		if floor_y == null:
			return
		at.origin = p.start.origin
	var y: float = floor_y
	if absf(at.origin.y - y) <= FLOOR_TOLERANCE and at.origin.is_equal_approx(actor.fighter.xform.origin):
		return
	at.origin.y = y
	actor.teleport(at)


# The height of the world-layer floor under `spot`, or null.
func _floor_under(actor: CombatActor, spot: Vector3) -> Variant:
	var space: PhysicsDirectSpaceState3D = actor.body.get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(spot + Vector3.UP * FLOOR_ABOVE, spot + Vector3.DOWN * FLOOR_BELOW, 1 << (CombatWorld.LAYER_WORLD - 1))
	var body: CollisionObject3D = actor.body as CollisionObject3D
	if body != null:
		query.exclude = [body.get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return null
	var point: Vector3 = hit["position"]
	return point.y


func _recover(p: _Pair, victim: bool, normal: bool) -> void:
	var actor: CombatActor = p.actor
	if p.fixed or not is_instance_valid(actor) or actor.body == null or _climbing(actor):
		return
	if actor.combatant().is_dead():
		return
	var driver: AnimationDriver = actor.body.get_node_or_null("AnimationDriver") as AnimationDriver
	if driver == null:
		return
	if not normal:
		driver.play_recovery(AnimationDriver.CLIP_STAGGER if actor.combatant().is_stunned() else RECOVERY_ABORT)
	elif victim:
		driver.play_recovery(AnimationDriver.CLIP_STAGGER if actor.combatant().is_stunned() else RECOVERY_VICTIM)
	else:
		driver.play_recovery(driver.locomotion_for(actor.fighter.velocity))
