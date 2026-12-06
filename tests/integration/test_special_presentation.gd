extends TestCase
# Specials on screen (S3.7d): SpecialPresentation puts the camera shots on the
# rig and blends back, plays the clips on the animation drivers, shows the
# prompts on the HUD, and the clash press does not also start a second opener.

var _root: Node3D = null
var _world: CombatWorld = null
var _director: SpecialDirector = null
var _view: SpecialPresentation = null
var _rig: CameraRig = null
var _hud: CombatHud = null
var _player: CombatActor = null
var _dummy: CombatActor = null


func after_each() -> void:
	if _root != null:
		_root.get_parent().remove_child(_root)
		_root.queue_free()
	_root = null
	_world = null
	_director = null
	_view = null
	_rig = null
	_hud = null
	_player = null
	_dummy = null


func _floor() -> void:
	var ground: StaticBody3D = StaticBody3D.new()
	ground.position = Vector3(0.0, -0.5, 0.0)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(30.0, 1.0, 30.0)
	shape.shape = box
	ground.add_child(shape)
	_root.add_child(ground)


# A standing mannequin fighter with its animation driver.
func _fighter(id: StringName, team: int, at: Vector3, yaw: float, moves: Array[ActionDefinition]) -> CombatActor:
	var player: bool = id == &"player"
	var body: Node3D = Node3D.new()
	body.name = String(id)
	body.position = at
	body.rotation.y = yaw
	_root.add_child(body)
	var rig_parts: Dictionary = MannequinSetup.attach(body, MannequinFactory.humanoid(), moves, false)
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = id
	actor.team = team
	actor.is_player = player
	actor.stats = PlaceholderMoves.player_stats() if player else PlaceholderMoves.dummy_stats()
	actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules() if player else PlaceholderMoves.dummy_hurt_capsules()
	actor.skeleton_path = NodePath("../Mannequin/Skeleton")
	body.add_child(actor)
	MannequinSetup.setup_drivers(actor, rig_parts)
	return actor


func _driver(actor: CombatActor) -> AnimationDriver:
	return actor.body.get_node("AnimationDriver") as AnimationDriver


# The player at the origin facing -Z, the dummy 2.6 m in front, a camera rig
# behind the player, the HUD, and the director with its presentation.
func _build() -> SceneTree:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	tree.root.add_child(_root)
	_floor()
	_world = CombatWorld.new()
	_root.add_child(_world)
	_player = _fighter(&"player", 0, Vector3.ZERO, 0.0, ProceduralClips.default_actions())
	var dummy_moves: Array[ActionDefinition] = [PlaceholderMoves.dummy_special().opener]
	_dummy = _fighter(&"dummy", 1, Vector3(0.0, 0.0, -2.6), PI, dummy_moves)
	_rig = CameraRig.new()
	_rig.target_path = _player.body.get_path()
	_root.add_child(_rig)
	_hud = CombatHud.new()
	_root.add_child(_hud)
	_director = SpecialDirector.new()
	_director.read_input = false
	_root.add_child(_director)
	return tree


func _wire() -> void:
	_director.bind(_world)
	_view = SpecialPresentation.new()
	_root.add_child(_view)
	_view.bind(_director, _rig, _hud)


func _fire(actor: CombatActor, s: SpecialDefinition) -> void:
	actor.combatant().meter.add_flat(100.0)
	assert_true(actor.combatant().start_action(s.opener), "opener starts")


func _until_locked(tree: SceneTree) -> bool:
	for i: int in 120:
		await tree.physics_frame
		if _director.runner.is_locked() and not _director.runner.in_clash():
			return true
	return false


func _prompt_text() -> String:
	var snap: Dictionary = _hud.snapshot()
	if not bool(snap.get("prompt_visible", false)):
		return ""
	var panel: Node = _hud.get_node("PromptPanel")
	var texts: PackedStringArray = PackedStringArray()
	for label: Node in panel.find_children("*", "Label", true, false):
		if (label as Label).visible:
			texts.append((label as Label).text)
	return " ".join(texts)


func test_a_lock_is_shown_and_the_camera_comes_back() -> void:
	var tree: SceneTree = _build()
	await tree.physics_frame
	await tree.physics_frame
	_wire()
	var s: SpecialDefinition = PlaceholderMoves.player_special()
	_director.register_special(&"player", s)
	await tree.process_frame
	assert_false(_rig.is_cinematic())
	assert_almost(_driver(_player).clip_length(&"player_heavy"), PlaceholderMoves.player_heavy().total_duration, 0.001)
	assert_almost(_driver(_player).clip_length(&"no_such_clip"), 0.0)
	_fire(_player, s)
	var locked: bool = await _until_locked(tree)
	assert_true(locked, "the opener confirms")
	if not locked:
		return
	var anchor: Transform3D = _director.runner.stage.combat_anchor
	assert_true(_rig.is_cinematic(), "the first shot is on the rig")
	assert_eq(_driver(_player).current_clip(), &"player_heavy")
	assert_eq(_driver(_dummy).current_clip(), &"stagger")
	# Past the first shot's 0.2 s blend and the hit-stop.
	for i: int in 36:
		await tree.physics_frame
	await tree.process_frame
	var first: CameraShotStep = null
	for step: SequenceStep in s.full_sequence.steps:
		if step is CameraShotStep:
			first = step as CameraShotStep
			break
	assert_vec_almost(_rig.camera.global_position, anchor * first.offset, 0.05, "the eye is on the combat anchor")
	var to_victim: Vector3 = (_dummy.body.global_position + Vector3.UP * 1.2 - _rig.camera.global_position).normalized()
	assert_gt((-_rig.camera.global_basis.z).dot(to_victim), 0.97, "it looks at the victim")
	assert_almost(_rig.camera.fov, first.fov, 0.5)
	assert_eq(_driver(_dummy).current_clip(), &"stagger", "locomotion does not take over the sequence's clip")
	assert_true(_driver(_dummy).is_playing_cinematic())
	# The resonance prompt, answered.
	var prompted: String = ""
	for i: int in 200:
		await tree.physics_frame
		if _director.runner.stage != null and _director.runner.stage.open_prompt != &"":
			await tree.process_frame
			prompted = _prompt_text()
			_director.press(InputActions.ATTACK_LIGHT)
			break
	assert_true(prompted.contains(tr("PROMPT_RESONANCE")), "the HUD shows the resonance prompt: '%s'" % prompted)
	for i: int in 240:
		await tree.physics_frame
		if not _director.runner.is_locked():
			break
	assert_false(_director.runner.is_locked())
	await tree.process_frame
	assert_eq(_prompt_text(), "", "no prompt left up")
	# 0.25 s blend back, with room to spare.
	for i: int in 30:
		await tree.physics_frame
	await tree.process_frame
	assert_false(_rig.is_cinematic(), "back to the orbit")
	assert_false(_driver(_dummy).is_playing_cinematic())
	# The victim cuts into a recovery clip at the exit (S3.7e), then idles.
	for i: int in 120:
		if _driver(_dummy).current_clip() == &"idle":
			break
		await tree.physics_frame
	assert_eq(_driver(_dummy).current_clip(), &"idle")
	assert_lt(_rig.camera.position.length(), 0.001, "the camera sits on its mount again")
	assert_gt(_dummy.combatant().posture.value, 0.0, "the answered resonance added posture damage")


func test_a_clash_shows_the_special_button_until_a_press() -> void:
	var tree: SceneTree = _build()
	await tree.physics_frame
	await tree.physics_frame
	_wire()
	var mine: SpecialDefinition = PlaceholderMoves.player_special()
	var theirs: SpecialDefinition = PlaceholderMoves.dummy_special()
	_director.register_special(&"player", mine)
	_director.register_special(&"dummy", theirs)
	assert_almost(_director.runner.clash_press_window(), 0.0, 0.001, "no window outside a clash")
	_fire(_player, mine)
	_fire(_dummy, theirs)
	for i: int in 60:
		await tree.physics_frame
		if _director.runner.in_clash():
			break
	assert_true(_director.runner.in_clash(), "the two openers clash")
	assert_almost(_director.runner.clash_press_window(), theirs.clash_answer_time, 0.001, "the player has until the boss answers")
	await tree.process_frame
	assert_true(_prompt_text().contains(tr("PROMPT_CLASH")), "'%s'" % _prompt_text())
	_director.press_clash()
	await tree.physics_frame
	await tree.physics_frame
	await tree.process_frame
	assert_eq(_prompt_text(), "", "taken: the prompt goes")


# PlayerBrain also buffers the special button as a special; a late press in a
# lost clash must not stay in the buffer to start a second opener.
func test_a_lost_clash_drops_the_buffered_special() -> void:
	var tree: SceneTree = _build()
	await tree.physics_frame
	await tree.physics_frame
	_wire()
	var mine: SpecialDefinition = PlaceholderMoves.player_special()
	var theirs: SpecialDefinition = PlaceholderMoves.dummy_special()
	_director.register_special(&"player", mine)
	_director.register_special(&"dummy", theirs)
	var ended: Array = []
	_director.runner.clash_ended.connect(func(w: StringName, l: StringName) -> void: ended.append([w, l]))
	_fire(_player, mine)
	_fire(_dummy, theirs)
	for i: int in 60:
		await tree.physics_frame
		if _director.runner.in_clash():
			break
	assert_true(_director.runner.in_clash())
	# About 0.1 s before the end of the 1.1 s struggle.
	for i: int in 60:
		await tree.physics_frame
	assert_true(_director.runner.in_clash(), "still struggling")
	_player.combatant().buffer.push(InputBuffer.Command.SPECIAL)
	for i: int in 12:
		await tree.physics_frame
		if not ended.is_empty():
			break
	assert_eq(ended, [[&"dummy", &"player"]], "the boss answered first")
	assert_eq(_player.combatant().buffer.peek(), InputBuffer.Command.NONE)


# A clip a cinematic asked for restarts from its beginning, holds while the
# fighter is locked, and a finisher's fall is not played twice.
func test_the_driver_holds_a_cinematic_clip() -> void:
	var tree: SceneTree = _build()
	await tree.physics_frame
	await tree.physics_frame
	var driver: AnimationDriver = _driver(_dummy)
	var c: Combatant = _dummy.combatant()
	assert_false(driver.play_cinematic(&"no_such_clip"))
	c.in_cinematic = true
	assert_true(driver.play_cinematic(&"hit_heavy"))
	for i: int in 6:
		await tree.physics_frame
	var player: AnimationPlayer = _dummy.body.get_node("Mannequin/AnimationPlayer") as AnimationPlayer
	await tree.process_frame
	assert_gt(player.current_animation_position, 0.02)
	driver.play_cinematic(&"hit_heavy")
	assert_almost(player.current_animation_position, 0.0, 0.001, "asked again, it starts again")
	c.health.damage(c.health.max_hp)
	driver.play_cinematic(&"fall")
	for i: int in 120:
		await tree.physics_frame
	c.in_cinematic = false
	await tree.physics_frame
	await tree.physics_frame
	assert_false(driver.is_playing_cinematic())
	assert_false(player.is_playing(), "the fall stays finished")


# An encounter: follow() binds the director when the presenter has loaded and
# registers the boss's special; its lock shows the brace prompt and the boss
# plays the sequence's clips.
func test_follows_an_encounter_presenter() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	tree.root.add_child(_root)
	_floor()
	_world = CombatWorld.new()
	_root.add_child(_world)
	_player = _fighter(&"player", 0, Vector3(0.0, 0.0, 0.0), 0.0, ProceduralClips.default_actions())
	var boss: BossDefinition = BossDefinition.new()
	boss.boss_id = &"special_boss"
	boss.display_name_key = "BOSS_TRAINING_DUMMY"
	boss.height = 2.4
	boss.scale_tier = BossDefinition.ScaleTier.S
	boss.stats = PlaceholderMoves.dummy_stats()
	boss.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	var entry: BossMoveEntry = BossMoveEntry.new()
	entry.action = PlaceholderMoves.dummy_sweep()
	entry.max_distance = 3.0
	var phase: BossPhaseDefinition = BossPhaseDefinition.new()
	phase.move_pool = [entry]
	boss.phases = [phase]
	var special: SpecialDefinition = PlaceholderMoves.dummy_special()
	boss.specials = [special]
	var actor: EncounterActorDef = EncounterActorDef.new()
	actor.actor_key = &"caster"
	actor.boss_id = &"special_boss"
	actor.spawn_offset = Vector3(0.0, 0.0, -2.4)
	var fight: EncounterDefinition = EncounterDefinition.new()
	fight.encounter_id = &"special_fight"
	fight.actors = [actor]
	_rig = CameraRig.new()
	_rig.target_path = _player.body.get_path()
	_root.add_child(_rig)
	_director = SpecialDirector.new()
	_director.read_input = false
	_root.add_child(_director)
	var presenter: EncounterPresenter = EncounterPresenter.new()
	_root.add_child(presenter)
	_view = SpecialPresentation.new()
	_root.add_child(_view)
	_view.follow(_director, presenter, _rig)
	var arena: Node3D = Node3D.new()
	_root.add_child(arena)
	var errors: PackedStringArray = await presenter.load_encounter(fight, {&"special_boss": boss}, _world, _player, arena)
	assert_empty(errors)
	assert_not_null(_director.runner, "bound once loaded")
	if _director.runner == null:
		return
	_hud = presenter.hud
	assert_eq(_view.hud, presenter.hud)
	presenter.encounter.brain_of(&"caster").held = true
	await tree.physics_frame
	await tree.physics_frame
	var caster: CombatActor = _world.actor_by_id(&"caster")
	caster.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -2.4)))
	_player.teleport(Transform3D.IDENTITY)
	await tree.physics_frame
	assert_true(caster.combatant().start_action(special.opener), "the boss opener starts")
	var locked: bool = await _until_locked(tree)
	assert_true(locked, "the boss's special was registered and confirms")
	if not locked:
		return
	assert_true(presenter.encounter.timer_paused)
	assert_true(_rig.is_cinematic())
	assert_eq(_driver(caster).current_clip(), &"dummy_special_opener")
	var prompted: String = ""
	for i: int in 200:
		await tree.physics_frame
		if _director.runner.stage != null and _director.runner.stage.open_prompt != &"":
			await tree.process_frame
			prompted = _prompt_text()
			break
	assert_true(prompted.contains(tr("PROMPT_BRACE")), "'%s'" % prompted)
