extends TestCase
# S4.F2: the rest of stage 4 in the playable fights: rumble on the player's
# health, FOV breathing and uncanny motion from the dread channels with their
# comfort sliders, the dread sounds following tension, the retro look on the
# fight's meshes, and the director off in cutscenes.

const DT: float = 1.0 / 60.0
const KEYS := ["comfort/haptics", "comfort/heartbeat_haptics", "comfort/fov_effects", "comfort/camera_shake", "comfort/uncanny_motion", "display/retro_look"]

var tree: SceneTree
var select: FightSelect
var _saved: Dictionary = {}
var _sent: Array[Vector2] = []
var _scale: float = 1.0
var _mode: Viewport.Scaling3DMode = Viewport.SCALING_3D_MODE_BILINEAR


func before_each() -> void:
	tree = Engine.get_main_loop() as SceneTree
	_sent = []
	_scale = tree.root.scaling_3d_scale
	_mode = tree.root.scaling_3d_mode
	for key: String in KEYS:
		_saved[key] = SettingsService.get_value(key)
		SettingsService.set_value(key, GameSettings.default_of(key))
	var scene: PackedScene = load("res://scenes/sandbox/fight_select.tscn")
	select = scene.instantiate() as FightSelect
	tree.root.add_child(select)
	await tree.process_frame


func after_each() -> void:
	if select != null and is_instance_valid(select):
		select.get_parent().remove_child(select)
		select.queue_free()
	select = null
	for key: String in _saved:
		SettingsService.set_value(key, _saved[key])
	SettingsService.save_now()
	tree.root.scaling_3d_scale = _scale
	tree.root.scaling_3d_mode = _mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_motors(weak: float, strong: float) -> void:
	_sent.append(Vector2(weak, strong))


func _felt() -> float:
	var best: float = 0.0
	for v: Vector2 in _sent:
		best = maxf(best, maxf(v.x, v.y))
	return best


# A still duelist fight: the world is paused so no move opens a telegraph.
func _still_fight() -> FightFeel:
	var problems: PackedStringArray = await select.start_fight(0)
	assert_empty(problems)
	select.world.paused = true
	return select.feel


# Holds tension at `tension` for some seconds; returns the largest FOV swing.
func _hold(feel: FightFeel, tension: float, seconds: float = 6.0) -> float:
	var swing: float = 0.0
	for i: int in int(seconds / DT):
		feel.dread.core.tension = tension
		feel.dread.step(DT)
		feel._process(DT)
		swing = maxf(swing, absf(feel.camera_rig.dread_fov_deg))
	return swing


func test_fight_rumbles_with_the_player_health() -> void:
	var feel: FightFeel = await _still_fight()
	assert_not_null(feel.haptics)
	feel.haptics.sink = _on_motors
	var health: HealthPool = select.presenter.player.combatant().health
	health.hp = health.max_hp * 0.1
	for i: int in 90:
		feel.haptics._process(DT)
	assert_gt(_felt(), 0.0, "the low health heartbeat follows the player's pool")
	SettingsService.set_value("comfort/haptics", 0.0)
	for i: int in 10:
		feel.haptics._process(DT)
	_sent.clear()
	var r: HitResult = HitResult.new()
	r.defender_id = &"player"
	r.outcome = HitResult.Outcome.HIT
	r.reaction = HitFeel.Reaction.CRITICAL
	r.hp_damage = 10.0
	EventBus.hit_resolved.emit(r)
	for i: int in 30:
		feel.haptics._process(DT)
	assert_eq(_felt(), 0.0, "vibration off")


func test_camera_and_uncanny_follow_tension_and_their_sliders() -> void:
	var feel: FightFeel = await _still_fight()
	assert_eq(feel.camera_rig, select.rig)
	assert_not_empty(feel.uncanny_layers(), "the boss's layers")
	var calm_swing: float = _hold(feel, 0.1)
	var calm_scale: float = feel.uncanny_layers()[0].dread_scale
	var tense_swing: float = _hold(feel, 0.9)
	assert_gt(tense_swing, calm_swing * 3.0)
	for m: UncannyModifier in feel.uncanny_layers():
		assert_gt(m.dread_scale, calm_scale)
		assert_almost(m.dread_scale, 0.9, 0.01)
	SettingsService.set_value("comfort/fov_effects", 0.0)
	SettingsService.set_value("comfort/uncanny_motion", 0.0)
	SettingsService.set_value("comfort/camera_shake", 0.0)
	_hold(feel, 0.9, 1.0)
	assert_eq(_hold(feel, 0.9), 0.0, "field of view effects off")
	assert_eq(feel.camera_rig.dread_roll, 0.0, "roll follows camera shake")
	for m: UncannyModifier in feel.uncanny_layers():
		assert_eq(m.dread_scale, 0.0, "uncanny motion off")


func test_the_rig_adds_the_breath_to_its_view() -> void:
	var feel: FightFeel = await _still_fight()
	var rig: CameraRig = feel.camera_rig
	rig.dread_fov_deg = 0.0
	rig.advance(0.0)
	var plain: float = rig.camera.fov
	rig.dread_fov_deg = 2.0
	rig.dread_roll = 0.02
	rig.advance(0.0)
	assert_almost(rig.camera.fov, plain + 2.0, 0.001)
	assert_almost(rig.camera.rotation.z, 0.02, 0.001)


func test_dread_sounds_follow_tension() -> void:
	var feel: FightFeel = await _still_fight()
	_hold(feel, 0.1, 0.5)
	feel.synth.update_params()
	var drone: float = feel.synth.drone.get_param(&"gain")
	var heart: float = feel.synth.heartbeat.get_param(&"gain")
	var rate: float = feel.synth.heartbeat.get_param(&"rate")
	_hold(feel, 0.9, 0.5)
	feel.synth.update_params()
	assert_gt(feel.synth.drone.get_param(&"gain"), drone)
	assert_gt(feel.synth.heartbeat.get_param(&"gain"), heart)
	assert_gt(feel.synth.heartbeat.get_param(&"rate"), rate)


func test_a_cutscene_switches_the_director_off() -> void:
	await select.start_fight(0)
	var feel: FightFeel = select.feel
	assert_false(feel.in_cutscene())
	var player: Combatant = select.presenter.player.combatant()
	player.in_cinematic = true
	await tree.physics_frame
	await tree.physics_frame
	assert_true(feel.in_cutscene())
	assert_false(feel.dread.core.active)
	assert_eq(feel.dread.core.channel(&"vignette"), 0.0)
	player.in_cinematic = false
	await tree.physics_frame
	await tree.physics_frame
	assert_true(feel.dread.core.active)


func _meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_meshes(child, out)


# Meshes that could take the retro material but do not wear it.
func _plain_meshes() -> int:
	var meshes: Array[MeshInstance3D] = []
	_meshes(select.stage, meshes)
	var plain: int = 0
	for m: MeshInstance3D in meshes:
		if RetroDresser.can_dress(m.get_active_material(0)):
			plain += 1
	return plain


func test_the_retro_look_covers_the_fight() -> void:
	var problems: PackedStringArray = await select.start_fight(3)
	assert_empty(problems)
	await tree.process_frame
	var feel: FightFeel = select.feel
	var meshes: Array[MeshInstance3D] = []
	_meshes(select.stage, meshes)
	assert_gt(float(meshes.size()), 30.0, "player, colossus, arena and devices")
	assert_eq(_plain_meshes(), 0, "every lit mesh is dressed")
	assert_eq(feel.retro.fade_end, float(ArenaRenderSettings.TIER_FOG_DEPTH[BossDefinition.ScaleTier.XL]), "the arena's fog depth")
	assert_almost(tree.root.scaling_3d_scale, SettingsService.get_float("display/retro_scale"), 0.001)
	SettingsService.set_value("display/retro_look", false)
	assert_gt(float(_plain_meshes()), 30.0, "as authored again")
	assert_eq(tree.root.scaling_3d_scale, 1.0)
