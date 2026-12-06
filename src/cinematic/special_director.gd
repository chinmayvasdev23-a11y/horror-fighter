class_name SpecialDirector
extends Node
# The scene owner of a fight's SpecialRunner (S3.7b, technical design §5).
# It lives in the story layer, above the CombatWorld and the Encounter, and
# only listens to them: it collects the hits CombatWorld resolves in a
# physics tick, steps the runner right after the world (and before the
# EncounterNode judges the step), and
#   - fills clearance_check with a physics sphere query on the world layer,
#   - takes the phase from the encounter (Encounter.main_phase),
#   - pauses the encounter's fight timer while a lock is held,
#   - keeps the locked pair's bodies on their simulation transforms (the
#     runner places the victim and MoveActorSteps move both; CombatActor
#     copies body -> fighter before each step, so the bodies must follow) and
#     resets their physics interpolation when they jump,
#   - routes the stage's time-scale requests to TimeService,
#   - reads the player's clash press (the special button) and the open
#     prompt's button, and drops that press from the player's input buffer
#     when the clash ends (PlayerBrain buffered it as a special too),
#   - re-emits the stage's camera, clip and prompt requests for the camera,
#     the animation driver and the prompt UI.
# Bind before the fight starts so nothing is missed.

signal camera_shot_requested(step: CameraShotStep)
signal animation_requested(actor_id: StringName, clip: StringName, speed: float)
signal prompt_shown(action: StringName, seconds: float, caption_key: String)
signal prompt_hidden
signal lock_started(attacker_id: StringName, victim_id: StringName)
signal lock_ended(attacker_id: StringName, victim_id: StringName, reason: StringName)

# CombatWorld steps at 0 and EncounterNode at 100: the runner goes between.
const STEP_PRIORITY: int = 50
# A body that moves farther than this in one step jumped (metres): its
# interpolation is reset so it does not glide there.
const SNAP_DISTANCE: float = 0.3

var runner: SpecialRunner = null
var world: CombatWorld = null
var encounter: Encounter = null
# Callable(actor_id: StringName, clip: StringName) -> float, clip lengths from
# the animation driver; 0 without one.
var clip_length: Callable = Callable()
# Tests and bots read input from here instead of the Input singleton.
var read_input: bool = true

var _results: Array[HitResult] = []
var _time_requests: Dictionary = {}
var _clash_pressed: bool = false


func _init() -> void:
	process_physics_priority = STEP_PRIORITY


func bind(combat_world: CombatWorld, fight: Encounter = null) -> void:
	world = combat_world
	encounter = fight
	runner = SpecialRunner.new(world.sim)
	runner.clearance_check = _clear_at
	# Lock-point specials and specials from a climb (S3.7c).
	runner.lock_points_of = _lock_points_of
	runner.climb = world.climbing
	if encounter != null:
		runner.phase_provider = encounter.main_phase
	world.hit_resolved.connect(_on_hit_resolved)
	runner.confirmed.connect(_on_confirmed)
	runner.lock_started.connect(_on_lock_started)
	runner.lock_ended.connect(_on_lock_ended)
	runner.clash_started.connect(_on_clash_started)
	runner.clash_ended.connect(_on_clash_ended)


func register_special(fighter_id: StringName, special: SpecialDefinition) -> void:
	if runner != null:
		runner.register_special(fighter_id, special)


# The player's clash press (the special button during a clash).
func press_clash() -> void:
	_clash_pressed = true


# Answers the open prompt.
func press(action: StringName) -> void:
	if runner != null:
		runner.press(action)


func _exit_tree() -> void:
	if runner != null:
		runner.abort()
	_release_time_requests()


func _physics_process(delta: float) -> void:
	if runner == null or world == null or world.paused:
		_results.clear()
		return
	if read_input:
		_poll_input()
	if _clash_pressed:
		_clash_pressed = false
		var player: SimFighter = _player()
		if player != null:
			runner.press_clash(player.id)
	var results: Array[HitResult] = _results.duplicate()
	_results.clear()
	runner.step(results, delta)
	if runner.is_locked():
		_sync_pair()


func _poll_input() -> void:
	if runner.in_clash() and Input.is_action_just_pressed(InputActions.SPECIAL):
		_clash_pressed = true
	var stage: SpecialStage = runner.stage
	if stage != null and stage.open_prompt != &"" and InputMap.has_action(stage.open_prompt):
		if Input.is_action_just_pressed(stage.open_prompt):
			runner.press(stage.open_prompt)


func _on_hit_resolved(result: HitResult) -> void:
	_results.append(result)


func _player() -> SimFighter:
	for f: SimFighter in world.sim.fighters:
		if f.combatant.is_player:
			return f
	return null


# The victim's spot must be free of world geometry (layer 1).
func _clear_at(spot: Vector3, radius: float) -> bool:
	if not is_inside_tree():
		return true
	var space: World3D = get_viewport().find_world_3d()
	if space == null:
		return true
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = radius
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	# Lifted by the radius plus a little, so the floor it stands on is no hit.
	query.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * (radius + 0.05))
	query.collision_mask = 1 << (CombatWorld.LAYER_WORLD - 1)
	query.collide_with_areas = false
	var hits: Array[Dictionary] = space.direct_space_state.intersect_shape(query, 1)
	return hits.is_empty()


# A lock-point victim (a colossus) and a climbing attacker are fixed: their
# bodies keep their own motion (S3.7c).
func _sync_pair() -> void:
	for id: StringName in [runner.lock.attacker_id, runner.lock.victim_id]:
		var actor: CombatActor = world.actor_by_id(id)
		if actor == null or actor.body == null or _fixed(id):
			continue
		var jumped: bool = actor.body.global_position.distance_to(actor.fighter.xform.origin) > SNAP_DISTANCE
		actor.body.global_transform = actor.fighter.xform
		if jumped:
			actor.body.reset_physics_interpolation()


func _on_confirmed(attacker_id: StringName, victim_id: StringName, _special: SpecialDefinition) -> void:
	# The runner placed the victim at the pair offset, or the attacker facing
	# a lock point (S3.7c): move the body that moved at once. A body already
	# where its fighter is (a fixed colossus, a climber) is left alone.
	for id: StringName in [attacker_id, victim_id]:
		var actor: CombatActor = world.actor_by_id(id)
		if actor == null or actor.body == null:
			continue
		if actor.body.global_transform.is_equal_approx(actor.fighter.xform):
			continue
		actor.body.global_transform = actor.fighter.xform
		actor.body.reset_physics_interpolation()


func _fixed(id: StringName) -> bool:
	return runner.stage != null and runner.stage.is_fixed(id)


func _lock_points_of(victim: SimFighter) -> Array:
	var actor: CombatActor = world.actor_by_id(victim.id)
	if actor == null:
		return []
	return actor.lock_points()


func _on_clash_started(first_id: StringName, second_id: StringName) -> void:
	_clash_pressed = false
	if encounter != null:
		encounter.timer_paused = true
	lock_started.emit(first_id, second_id)


# The clash press is the special button, which PlayerBrain also buffers as a
# special: pressed late in a lost clash it would start a second opener.
func _on_clash_ended(_winner_id: StringName, _loser_id: StringName) -> void:
	var player: SimFighter = _player()
	if player != null and player.combatant.buffer.peek() == InputBuffer.Command.SPECIAL:
		player.combatant.buffer.clear()


func _on_lock_started(attacker_id: StringName, victim_id: StringName, _sequence: CinematicSequence) -> void:
	if encounter != null:
		encounter.timer_paused = true
	var stage: SpecialStage = runner.stage
	if stage != null:
		stage.clip_length = _clip_length
		stage.camera_shot_requested.connect(_on_camera_shot)
		stage.animation_requested.connect(_on_animation)
		stage.prompt_shown.connect(_on_prompt_shown)
		stage.prompt_hidden.connect(_on_prompt_hidden)
		stage.time_scale_requested.connect(_on_time_scale_requested)
		stage.time_scale_cleared.connect(_on_time_scale_cleared)
	lock_started.emit(attacker_id, victim_id)


func _on_lock_ended(attacker_id: StringName, victim_id: StringName, reason: StringName) -> void:
	if encounter != null:
		encounter.timer_paused = false
	_release_time_requests()
	prompt_hidden.emit()
	lock_ended.emit(attacker_id, victim_id, reason)


func _clip_length(actor: StringName, clip: StringName) -> float:
	if not clip_length.is_valid():
		return 0.0
	var length: float = clip_length.call(_actor_id(actor), clip)
	return length


func _actor_id(actor: StringName) -> StringName:
	var stage: SpecialStage = runner.stage
	if stage != null:
		var f: SimFighter = stage.fighter(actor)
		if f != null:
			return f.id
	return actor


func _on_camera_shot(step: CameraShotStep) -> void:
	camera_shot_requested.emit(step)


func _on_animation(actor: StringName, clip: StringName, speed: float) -> void:
	animation_requested.emit(_actor_id(actor), clip, speed)


func _on_prompt_shown(action: StringName, seconds: float, caption_key: String) -> void:
	prompt_shown.emit(action, seconds, caption_key)


func _on_prompt_hidden() -> void:
	prompt_hidden.emit()


func _on_time_scale_requested(request_id: StringName, scale: float) -> void:
	var key: StringName = StringName("special_%s" % request_id)
	_time_requests[key] = true
	TimeService.request(key, scale, TimeService.PRIORITY_CINEMATIC)


func _on_time_scale_cleared(request_id: StringName) -> void:
	var key: StringName = StringName("special_%s" % request_id)
	if _time_requests.erase(key):
		TimeService.release(key)


func _release_time_requests() -> void:
	for key: Variant in _time_requests.keys():
		TimeService.release(StringName(str(key)))
	_time_requests.clear()
