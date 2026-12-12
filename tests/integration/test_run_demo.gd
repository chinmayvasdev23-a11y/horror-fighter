extends TestCase
# S5.10: the playable placeholder run. The menu starts a run, the story plays
# on the comic pages and the path scene, the next boss is chosen, its stub
# loads into a fight, and the menu takes a saved run up again. The run uses a
# store of its own, not the player's.

var tree: SceneTree
var demo: RunDemo
var dir: String = ""
var store: SaveStore
var previous: RunSession


func before_each() -> void:
	tree = Engine.get_main_loop() as SceneTree
	dir = "user://test_run_demo_%d" % Time.get_ticks_usec()
	store = SaveStore.new(dir)
	previous = RunService.session
	RunService.use_session(RunSession.new(store))
	await _open()


func after_each() -> void:
	_close()
	RunService.use_session(previous)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)


func _open() -> void:
	var scene: PackedScene = load("res://scenes/sandbox/run_demo.tscn")
	demo = scene.instantiate() as RunDemo
	demo.seed_override = 21
	tree.root.add_child(demo)
	await tree.process_frame


func _close() -> void:
	if demo != null and is_instance_valid(demo):
		demo.get_parent().remove_child(demo)
		demo.queue_free()
	demo = null


# Presses through the story until the screen is one of `screens`.
func _read_on(screens: Array) -> bool:
	for i: int in 600:
		if screens.has(demo.screen):
			return true
		if demo.screen == RunDemo.Screen.STORY and demo.rail != null:
			demo.rail.sequencer.press(InputActions.INTERACT)
			demo.rail.sequencer.skip()
			demo.rail.sequencer.choose(0)
		elif demo.screen == RunDemo.Screen.STORY or demo.screen == RunDemo.Screen.CHOICE:
			# The opening has a choice of its own, and the next boss is one.
			if demo.comic.choice_buttons().is_empty():
				demo.sequencer.press(InputActions.INTERACT)
			else:
				demo.sequencer.choose(0)
		await tree.process_frame
	return false


# From the fight that is loading to its first frames.
func _loaded() -> bool:
	for i: int in 600:
		if demo.screen == RunDemo.Screen.FIGHT:
			return true
		await tree.process_frame
	return false


func _win_and_go_on() -> void:
	demo.debug_win()
	assert_eq(demo.screen, RunDemo.Screen.FIGHT_OVER)
	demo.press_on()
	assert_eq(demo.screen, RunDemo.Screen.FIGHT_OVER, "a press right after the fight does not skip the result")
	demo._process(RunDemo.RESULT_DELAY)
	demo.press_on()


func test_opens_on_the_menu_with_each_length() -> void:
	assert_eq(demo.screen, RunDemo.Screen.MENU)
	assert_null(demo.stage)
	assert_false(demo.continue_run(), "nothing saved yet")
	assert_false(demo.start_run(14))


func test_story_fight_choice_and_the_next_fight() -> void:
	assert_true(demo.start_run(13))
	assert_eq(demo.screen, RunDemo.Screen.STORY)
	assert_true(demo.comic.is_open(), "the opening is on screen")
	assert_true(await _read_on([RunDemo.Screen.LOADING, RunDemo.Screen.FIGHT]), "the story leads to a fight")
	assert_true(await _loaded())
	var first: StringName = demo.flow.next_boss
	assert_true(PlaceholderRoster.has(first))
	assert_not_null(demo.stage.presenter.encounter)
	assert_false(demo.comic.is_open(), "the pages are put away")
	assert_not_null(demo.stage.feel)
	var actors: Array = demo.stage.presenter.actors.values()
	assert_not_empty(actors)
	var boss: CombatActor = actors[0]
	var meshes: Array[Node] = boss.get_parent().find_children("*", "MeshInstance3D", true, false)
	var tinted: int = 0
	for node: Node in meshes:
		var mesh: BoxMesh = (node as MeshInstance3D).mesh as BoxMesh
		if mesh != null and mesh.material is StandardMaterial3D:
			if (mesh.material as StandardMaterial3D).albedo_color.is_equal_approx(PlaceholderRoster.tint_of(first)):
				tinted += 1
	assert_gt(float(tinted), 0.0, "the stub wears its colour")
	for f: int in 30:
		await tree.physics_frame
	assert_false(demo.stage.player.combatant().is_dead())

	_win_and_go_on()
	assert_true(await _read_on([RunDemo.Screen.CHOICE]), "the resolution, then the choice")
	for i: int in 120:
		if not demo.comic.choice_buttons().is_empty():
			break
		await tree.process_frame
	var buttons: Array[Button] = demo.comic.choice_buttons()
	assert_eq(buttons.size(), 3)
	var offered: Array[BossCandidate] = demo.flow.candidates()
	assert_eq(buttons[0].text, demo.clue_text(offered[0]))
	assert_true(buttons[0].text.begins_with("Something of "), buttons[0].text)
	buttons[1].pressed.emit()
	await tree.process_frame
	await tree.process_frame
	assert_eq(demo.flow.next_boss, offered[1].boss_id, "the chosen boss is next")
	assert_true(await _read_on([RunDemo.Screen.LOADING, RunDemo.Screen.FIGHT]))
	assert_true(await _loaded())
	assert_eq(demo.flow.session.boss_index(), 1)
	assert_true(demo.codex.world.codex_seen(WorldState.pair_key(first, offered[1].boss_id)), "the codex has the pair")
	await tree.process_frame
	assert_eq(tree.get_nodes_in_group(CombatWorld.GROUP).size(), 1)


func test_the_menu_keeps_the_run_and_a_new_scene_continues_it() -> void:
	demo.start_run(13)
	assert_true(await _read_on([RunDemo.Screen.LOADING, RunDemo.Screen.FIGHT]))
	assert_true(await _loaded())
	var boss: StringName = demo.flow.next_boss
	demo.show_menu()
	assert_eq(demo.screen, RunDemo.Screen.MENU)
	assert_null(demo.stage)
	await tree.process_frame
	assert_eq(tree.get_nodes_in_group(CombatWorld.GROUP).size(), 0)
	_close()
	await _open()
	assert_true(demo.continue_run())
	assert_true(await _loaded())
	assert_eq(demo.flow.next_boss, boss)
	assert_eq(demo.stage.presenter.attempt, 1, "a retry")


func test_leaving_during_the_story_leaves_nothing_running() -> void:
	demo.start_run(13)
	await tree.process_frame
	demo.show_menu()
	assert_false(demo.sequencer.is_running())
	assert_false(demo.comic.is_open())
	assert_true(demo.continue_run())
	assert_eq(demo.screen, RunDemo.Screen.STORY)


func test_a_defeat_offers_the_same_fight_again() -> void:
	demo.start_run(13)
	assert_true(await _read_on([RunDemo.Screen.LOADING, RunDemo.Screen.FIGHT]))
	assert_true(await _loaded())
	var boss: StringName = demo.flow.next_boss
	demo.stage.presenter.encounter.ended.emit(Encounter.OUTCOME_DEFEAT)
	assert_eq(demo.screen, RunDemo.Screen.FIGHT_OVER)
	demo._process(RunDemo.RESULT_DELAY)
	demo.press_on()
	assert_true(await _loaded())
	assert_eq(demo.flow.next_boss, boss)
	assert_eq(demo.stage.presenter.attempt, 1)


func test_the_halfway_path_scene_and_the_end() -> void:
	# The run is played headless up to where the path scene is due.
	var flow: RunFlow = demo.flow
	assert_true(flow.start(13, 33))
	for n: int in 7:
		if flow.step() == RunFlow.Step.AFTERMATH:
			for beat: RunBeat in flow.aftermath():
				flow.beat_played(beat)
			flow.finish_aftermath()
		flow.choose(flow.candidates()[0].boss_id)
		for beat: RunBeat in flow.approach():
			flow.beat_played(beat)
		flow.finish_approach()
		flow.begin_fight()
		flow.finish_fight(Encounter.OUTCOME_VICTORY)
	assert_true(demo.continue_run())
	for i: int in 600:
		if demo.rail != null:
			break
		demo.sequencer.press(InputActions.INTERACT)
		await tree.process_frame
	assert_not_null(demo.rail, "half way, the path scene")
	assert_true(demo.rail.stage is StoryRailStage)
	assert_true(await _read_on([RunDemo.Screen.CHOICE]))
	assert_null(demo.rail, "the path scene is gone")
	assert_true(demo.codex.world.codex_seen(Codex.storylet_key(PlaceholderStory.MIDPOINT)))

	# The rest of the run, then the last fight on screen.
	demo.show_menu()
	while flow.session.boss_index() < 12:
		if flow.step() == RunFlow.Step.AFTERMATH:
			flow.finish_aftermath()
		flow.choose(flow.candidates()[0].boss_id)
		flow.finish_approach()
		flow.begin_fight()
		flow.finish_fight(Encounter.OUTCOME_VICTORY)
	assert_true(demo.continue_run())
	assert_true(await _read_on([RunDemo.Screen.LOADING, RunDemo.Screen.FIGHT]))
	assert_true(await _loaded())
	_win_and_go_on()
	assert_true(await _read_on([RunDemo.Screen.END]), "the ending, then the end screen")
	assert_eq(demo.codex.endings_reached().size(), 1)
	assert_false(flow.has_saved_run())
	demo._process(RunDemo.RESULT_DELAY)
	demo.press_on()
	assert_eq(demo.screen, RunDemo.Screen.MENU)
