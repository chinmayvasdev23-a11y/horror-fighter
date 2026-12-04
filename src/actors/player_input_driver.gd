class_name PlayerInputDriver
extends Node
# Feeds device input to the player's brain before each combat step and
# manages lock-on (technical design §4.12, §9). Runs before CombatWorld
# thanks to its lower physics priority.

@export var actor_path: NodePath
@export var camera_rig_path: NodePath
@export var max_lock_distance: float = 30.0

var lock_actor: CombatActor = null
var lock_socket: StringName = &""


func _ready() -> void:
	process_physics_priority = -10


func _physics_process(_delta: float) -> void:
	var actor: CombatActor = get_node_or_null(actor_path) as CombatActor
	if actor == null or actor.fighter == null:
		return
	var brain: PlayerBrain = actor.fighter.brain as PlayerBrain
	if brain == null:
		return
	var rig: CameraRig = get_node_or_null(camera_rig_path) as CameraRig
	brain.intent.read_from_devices()
	if rig != null:
		brain.camera_yaw = rig.yaw
	_update_lock(actor, brain, rig)


func _update_lock(actor: CombatActor, brain: PlayerBrain, rig: CameraRig) -> void:
	var world: CombatWorld = CombatWorld.find(actor)
	if world == null:
		return
	if lock_actor != null and (not is_instance_valid(lock_actor) or lock_actor.combatant().is_dead()):
		_release(rig)
	if brain.intent.is_pressed(InputActions.LOCK_ON):
		if lock_actor != null:
			_release(rig)
		else:
			_acquire(actor, world, rig)
	elif lock_actor != null:
		var direction: int = 0
		if brain.intent.is_pressed(InputActions.LOCK_SWITCH_RIGHT):
			direction = 1
		elif brain.intent.is_pressed(InputActions.LOCK_SWITCH_LEFT):
			direction = -1
		if direction != 0:
			_switch(actor, world, rig, direction)
	brain.has_lock = lock_actor != null
	if lock_actor != null:
		brain.lock_point = lock_actor.socket_world(lock_socket)


func _candidates(actor: CombatActor, world: CombatWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for enemy: CombatActor in world.enemies_of(actor):
		out.append_array(enemy.lock_points())
	return out


func _acquire(actor: CombatActor, world: CombatWorld, rig: CameraRig) -> void:
	var candidates: Array[Dictionary] = _candidates(actor, world)
	var cam_pos: Vector3 = rig.camera.global_position if rig != null else actor.fighter.position()
	var cam_fwd: Vector3 = rig.forward() if rig != null else actor.fighter.forward()
	var index: int = LockOnSelector.pick(cam_pos, cam_fwd, candidates, actor.fighter.position(), max_lock_distance)
	if index < 0:
		return
	_set_lock(candidates[index], rig)


func _switch(actor: CombatActor, world: CombatWorld, rig: CameraRig, direction: int) -> void:
	var candidates: Array[Dictionary] = _candidates(actor, world)
	var current: int = -1
	for i: int in candidates.size():
		if candidates[i]["actor"] == lock_actor and candidates[i]["socket"] == lock_socket:
			current = i
	var cam_pos: Vector3 = rig.camera.global_position if rig != null else actor.fighter.position()
	var cam_right: Vector3 = rig.global_basis.x if rig != null else Vector3.RIGHT
	var next: int = LockOnSelector.cycle(cam_pos, cam_right, candidates, current, direction)
	if next >= 0:
		_set_lock(candidates[next], rig)


func _set_lock(candidate: Dictionary, rig: CameraRig) -> void:
	lock_actor = candidate["actor"]
	lock_socket = candidate["socket"]
	if rig != null:
		rig.set_lock_target(_lock_info)


func _release(rig: CameraRig) -> void:
	lock_actor = null
	lock_socket = &""
	if rig != null:
		rig.clear_lock_target()


func _lock_info() -> Dictionary:
	if lock_actor == null or not is_instance_valid(lock_actor):
		return {}
	return {"position": lock_actor.socket_world(lock_socket), "giant": lock_actor.giant}
