class_name SpecialPresentation
extends Node
# Puts a fight's specials on screen (S3.7d, technical design §5). It sits in
# the story layer beside the SpecialDirector, listens to it and drives the
# layers below:
#   - camera shots go to the CameraRig, placed on the combat anchor, and the
#     rig blends back over BLEND_BACK when the lock ends,
#   - clip requests go to each fighter's AnimationDriver, which also gives the
#     director its clip lengths,
#   - prompts go to the CombatHud; a clash shows the special button for as
#     long as a press can still come first,
#   - a PairCoordinator child drives the pair's contacts, puts both on the
#     floor at the exit and cuts them into recovery clips (S3.7e).
# It registers the specials the fighters own. It only presents: the rules are
# the SpecialRunner's.
#
# Use bind() after SpecialDirector.bind(), or follow() to do both for an
# EncounterPresenter once its fight has loaded. The camera and the HUD are
# optional.

const BLEND_BACK: float = 0.25
const CLASH_CAPTION: String = "PROMPT_CLASH"
# Where a shot looks on a fighter without a torso socket (metres above feet).
const LOOK_HEIGHT: float = 1.2
# How far ahead a shot with no look_at_actor looks along the anchor's -Z.
const LOOK_AHEAD: float = 4.0

var director: SpecialDirector = null
var camera_rig: CameraRig = null
var hud: CombatHud = null
# Contacts, floor snap and recovery clips for the locked pair (S3.7e).
var pair: PairCoordinator = null

var _presenter: EncounterPresenter = null
# A prompt this node put on the HUD is up, and whether it is a clash's.
var _prompt_up: bool = false
var _clash_prompt: bool = false


func bind(special_director: SpecialDirector, rig: CameraRig = null, combat_hud: CombatHud = null) -> void:
	if special_director == null or special_director.runner == null:
		push_error("SpecialPresentation.bind needs a SpecialDirector already bound to a world")
		return
	director = special_director
	camera_rig = rig
	hud = combat_hud
	director.clip_length = _clip_length
	director.camera_shot_requested.connect(_on_camera_shot)
	director.animation_requested.connect(_on_animation)
	director.prompt_shown.connect(_on_prompt_shown)
	director.prompt_hidden.connect(_on_prompt_hidden)
	director.lock_ended.connect(_on_lock_ended)
	director.runner.clash_started.connect(_on_clash_started)
	director.runner.clash_press_taken.connect(_on_clash_press_taken)
	if pair == null:
		pair = PairCoordinator.new()
		pair.name = "PairCoordinator"
		add_child(pair)
		pair.bind(director)


# Stages the specials of the presenter's fight: when it has loaded (call this
# before load_encounter()), binds the director to its world and encounter,
# takes its HUD and registers the player's and every boss's specials, summons
# included.
func follow(special_director: SpecialDirector, presenter: EncounterPresenter, rig: CameraRig = null) -> void:
	director = special_director
	camera_rig = rig
	_presenter = presenter
	presenter.loaded.connect(_on_presenter_loaded)


# The special in a player's moveset.
func register_player(actor: CombatActor) -> void:
	if director == null or actor == null or actor.fighter == null:
		return
	var brain: PlayerBrain = actor.fighter.brain as PlayerBrain
	if brain != null and brain.moveset.special != null:
		director.register_special(actor.fighter.id, brain.moveset.special)


func register_boss(fighter_id: StringName, boss: BossDefinition) -> void:
	if director == null or boss == null:
		return
	for special: SpecialDefinition in boss.specials:
		director.register_special(fighter_id, special)


func _exit_tree() -> void:
	if camera_rig != null and is_instance_valid(camera_rig):
		camera_rig.end_cinematic(0.0)
	_take_down_prompt()


func _on_presenter_loaded() -> void:
	var fight: Encounter = _presenter.encounter
	director.bind(_presenter.world, fight)
	bind(director, camera_rig, _presenter.hud)
	register_player(_presenter.player)
	for key: StringName in fight.spawned_actors():
		register_boss(key, fight.boss_of(key))
	fight.actor_spawned.connect(_on_actor_spawned)


func _on_actor_spawned(actor_key: StringName, fighter: SimFighter) -> void:
	register_boss(fighter.id, _presenter.encounter.boss_of(actor_key))


func _actor(id: StringName) -> CombatActor:
	if director == null or director.world == null:
		return null
	return director.world.actor_by_id(id)


# MannequinSetup puts the body's driver beside the CombatActor.
func _driver(id: StringName) -> AnimationDriver:
	var actor: CombatActor = _actor(id)
	if actor == null or actor.body == null:
		return null
	return actor.body.get_node_or_null("AnimationDriver") as AnimationDriver


func _clip_length(actor_id: StringName, clip: StringName) -> float:
	var driver: AnimationDriver = _driver(actor_id)
	return driver.clip_length(clip) if driver != null else 0.0


func _on_animation(actor_id: StringName, clip: StringName, speed: float) -> void:
	var driver: AnimationDriver = _driver(actor_id)
	if driver != null:
		driver.play_cinematic(clip, speed)


# The shot's position is `offset` in the frame of its anchor (the combat
# anchor); it looks at its actor, or along the anchor's -Z.
func _on_camera_shot(step: CameraShotStep) -> void:
	if camera_rig == null or director.runner.stage == null:
		return
	var stage: SpecialStage = director.runner.stage
	var anchor: Transform3D = stage.anchor(step.anchor)
	var eye: Vector3 = anchor * step.offset
	var look: Callable = Callable()
	var watched: SimFighter = stage.fighter(step.look_at_actor) if step.look_at_actor != &"" else null
	var actor: CombatActor = _actor(watched.id) if watched != null else null
	if actor != null and actor.body != null:
		look = _look_point.bind(actor)
	else:
		var ahead: Vector3 = eye + anchor.basis * Vector3.FORWARD * LOOK_AHEAD
		look = func() -> Vector3: return ahead
	var focus: Variant = look.call()
	var from: Vector3 = focus if focus is Vector3 else anchor.origin
	camera_rig.set_cinematic_shot(camera_rig.clear_eye(from, eye), look, step.fov, step.blend_time)


# The actor's torso, where it is drawn this frame; null once it is gone.
func _look_point(actor: Variant) -> Variant:
	if not is_instance_valid(actor):
		return null
	var combat: CombatActor = actor
	var offset: Vector3 = combat.socket_offsets.get(&"torso", Vector3(0.0, LOOK_HEIGHT, 0.0))
	return combat.body.get_global_transform_interpolated() * offset


func _on_prompt_shown(action: StringName, seconds: float, caption_key: String) -> void:
	_put_up_prompt(action, seconds, caption_key)


# The director also sends this at every lock's end, prompt or not.
func _on_prompt_hidden() -> void:
	_take_down_prompt()


func _put_up_prompt(action: StringName, seconds: float, caption_key: String) -> void:
	if hud != null:
		hud.show_prompt(action, seconds, caption_key)
		_prompt_up = true
	_clash_prompt = false


# Only a prompt this node put up: someone else's (a device's) stays.
func _take_down_prompt() -> void:
	if _prompt_up and hud != null and is_instance_valid(hud):
		hud.hide_prompt()
	_prompt_up = false
	_clash_prompt = false


func _on_clash_started(first_id: StringName, second_id: StringName) -> void:
	for id: StringName in [first_id, second_id]:
		var actor: CombatActor = _actor(id)
		if actor != null and actor.is_player:
			_put_up_prompt(InputActions.SPECIAL, director.runner.clash_press_window(), CLASH_CAPTION)
			_clash_prompt = true
			return


# Somebody pressed first (the player, or a boss on its answer time).
func _on_clash_press_taken(_fighter_id: StringName) -> void:
	if _clash_prompt:
		_take_down_prompt()


func _on_lock_ended(_attacker_id: StringName, _victim_id: StringName, _reason: StringName) -> void:
	if camera_rig != null:
		camera_rig.end_cinematic(BLEND_BACK)
