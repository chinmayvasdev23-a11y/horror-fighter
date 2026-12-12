extends TestCase
# S5.7: the placeholder path scene played in a live tree: the walk, the look,
# the gaze (with walls), examining, the hidden collectible and the choice.

const STEP: float = 1.0 / 60.0

var _root: Node3D = null
var _rail: RailScene = null
var _view: RailView = null
var _found: Array[StringName] = []
var _events: Array = []
var _saved: Dictionary = {}


func before_each() -> void:
	for key: String in ["comfort/camera_shake", "captions/size", "captions/speaker_names", "gameplay/camera_invert_y"]:
		_saved[key] = SettingsService.get_value(key)
		SettingsService.set_value(key, GameSettings.default_of(key))
	var tree_root: Window = (Engine.get_main_loop() as SceneTree).root
	_root = Node3D.new()
	_root.name = "RailTest"
	tree_root.add_child(_root)
	PlaceholderRail.build_world(_root)
	_rail = RailScene.new()
	_root.add_child(_rail)
	# The test drives the walk and the gaze itself.
	_rail.set_process(false)
	_view = _rail.view
	_view.set_physics_process(false)
	_found = []
	_events = []
	EventBus.collectible_found.connect(_on_found)
	EventBus.game_event.connect(_on_event)


func after_each() -> void:
	EventBus.collectible_found.disconnect(_on_found)
	EventBus.game_event.disconnect(_on_event)
	for key: String in _saved.keys():
		SettingsService.set_value(key, _saved[key])
	_root.get_parent().remove_child(_root)
	_root.queue_free()


func test_the_walk_stops_at_the_mark_and_turns_to_the_wall() -> void:
	await _start()
	assert_true(_view.is_moving())
	assert_vec_almost(_view.eye(), Vector3(0.0, 1.6, 0.0), 0.01)
	var fastest: float = 0.0
	var before: Vector3 = _view.eye()
	var steps: int = 0
	while _view.is_moving() and steps < 900:
		_rail.step(STEP)
		fastest = maxf(fastest, _view.eye().distance_to(before) / STEP)
		before = _view.eye()
		assert_almost(_view.camera.global_rotation.z, 0.0, 0.0001, "no roll")
		steps += 1
	_steps(30)
	assert_between(fastest, 1.0, PlaceholderRail.definition().speed + 0.01)
	assert_vec_almost(_view.eye(), Vector3(0.0, 1.6, -PlaceholderRail.PORTRAIT_STOP), 0.01)
	assert_almost(rad_to_deg(_view.look.base_yaw), 40.0, 0.5, "turned to the portrait's side")
	assert_eq(_view.hud.line_text(), str(TranslationServer.translate("RAIL_LINE_PORTRAIT")))
	assert_eq(_view.hud.speaker_text(), "Narrator")


func test_looking_at_something_examines_it_once() -> void:
	await _start()
	_arrive()
	_view.look_toward(PlaceholderRail.PORTRAIT_AT)
	_gaze(0.5)
	assert_between(_view.hud.ring_fraction(), 0.4, 0.6)
	assert_eq(_view.hud.name_text(), "Portrait")
	assert_eq(_view.hud.note_text(), "")
	_gaze(0.7)
	assert_eq(_view.hud.note_text(), str(TranslationServer.translate("RAIL_PORTRAIT_NOTE")))
	assert_true(_rail.stage.get_flag(PlaceholderRail.FLAG_PORTRAIT))
	assert_eq(_events.size(), 1)
	_view.look_toward(Vector3(0.0, 1.6, -12.0))
	_gaze(1.0)
	_view.look_toward(PlaceholderRail.PORTRAIT_AT)
	_gaze(2.0)
	assert_eq(_events.size(), 1, "examined once")


func test_the_hidden_doll_is_found_by_looking() -> void:
	await _start()
	_arrive()
	_view.look_toward(PlaceholderRail.DOLL_AT)
	_gaze(0.3)
	assert_eq(_view.hud.name_text(), "", "nothing names a hidden thing")
	assert_true(_view.hud.ring_fraction() > 0.0)
	_gaze(1.0)
	assert_eq(_found, [PlaceholderRail.DOLL] as Array[StringName])
	assert_true(_view.is_found(PlaceholderRail.DOLL))
	_rail.play(PlaceholderRail.definition(), [PlaceholderRail.DOLL])
	await _physics(2)
	_arrive()
	_view.look_toward(PlaceholderRail.DOLL_AT)
	_gaze(2.0)
	assert_eq(_found.size(), 1, "already in the save")


func test_a_wall_hides_a_thing_from_the_gaze() -> void:
	await _start()
	_arrive()
	var screen: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var volume: BoxShape3D = BoxShape3D.new()
	volume.size = Vector3(0.1, 3.0, 2.0)
	shape.shape = volume
	screen.add_child(shape)
	screen.position = Vector3(-0.8, 1.5, -3.7)
	_root.add_child(screen)
	await _physics(2)
	_view.look_toward(PlaceholderRail.PORTRAIT_AT)
	_gaze(2.0)
	assert_eq(_view.hud.note_text(), "")
	assert_almost(_view.hud.ring_fraction(), 0.0)


func test_a_door_is_chosen_by_looking_at_it() -> void:
	await _start()
	_to_the_choice()
	_gaze(0.1)
	assert_false(_view.is_spot(0) or _view.is_spot(1), "the doors are in sight")
	assert_true(_view.is_spot(2), "nothing to look at for waiting")
	assert_true(_view.hud.marker(0) != null and _view.hud.marker(1) != null and _view.hud.marker(2) != null)
	assert_eq(Input.mouse_mode, Input.MOUSE_MODE_CAPTURED if DisplayServer.get_name() != "headless" else Input.mouse_mode, "mouse look goes on")
	_gaze(2.0)
	assert_eq(_rail.sequencer.choice(PlaceholderRail.CHOICE), &"", "looking down the middle chooses nothing")
	_view.look_toward(PlaceholderRail.RIGHT_DOOR_AT)
	_gaze(1.0)
	assert_eq(_rail.sequencer.choice(PlaceholderRail.CHOICE), &"")
	_gaze(0.7)
	_steps(2)
	assert_eq(_rail.sequencer.choice(PlaceholderRail.CHOICE), &"right")
	assert_eq(_view.hud.line_text(), str(TranslationServer.translate("RAIL_LINE_RIGHT")))
	assert_true(_view.hud.marker(0) == null and _view.answer_object(2) == null, "the choice is gone")


func test_interact_selects_what_is_looked_at_without_passing_the_line() -> void:
	await _start()
	_arrive()
	_view.look_toward(PlaceholderRail.PORTRAIT_AT)
	_gaze(0.1)
	_view.press(InputActions.INTERACT)
	_steps(2)
	assert_eq(_events.size(), 1, "selected at once")
	assert_eq(_view.hud.line_text(), str(TranslationServer.translate("RAIL_LINE_PORTRAIT")), "the line stays")
	_view.press(InputActions.INTERACT)
	_steps(2)
	assert_eq(_view.hud.line_text(), "", "the next press reads on")
	assert_true(_view.is_moving())


func test_an_answer_out_of_sight_gets_a_spot_to_look_at() -> void:
	var scene: RailSceneDef = PlaceholderRail.definition()
	# The left door moved behind the player.
	scene.find_object(&"left_door").position = Vector3(0.0, 1.25, 1.0)
	_rail.play(scene)
	await _physics(2)
	_to_the_choice()
	_gaze(0.1)
	assert_true(_view.is_spot(0) and _view.is_spot(2))
	assert_false(_view.is_spot(1))
	assert_true(_view.answer_object(0).position.distance_to(_view.answer_object(2).position) > 0.5, "side by side")
	_look_at_answer(0)
	_gaze(1.0)
	assert_eq(_rail.sequencer.choice(PlaceholderRail.CHOICE), &"", "not yet")
	_gaze(0.7)
	_steps(2)
	assert_eq(_rail.sequencer.choice(PlaceholderRail.CHOICE), &"left")


func test_a_click_selects_the_answer_looked_at() -> void:
	await _start()
	_to_the_choice()
	_gaze(0.1)
	_view.press(InputActions.ATTACK_LIGHT)
	_steps(2)
	assert_eq(_rail.sequencer.choice(PlaceholderRail.CHOICE), &"", "nothing under the reticle")
	_look_at_answer(2)
	_gaze(0.1)
	_view.press(InputActions.ATTACK_LIGHT)
	_steps(2)
	assert_eq(_rail.sequencer.choice(PlaceholderRail.CHOICE), &"wait")


func test_skipping_walks_to_the_choice_and_stops_there() -> void:
	await _start()
	_view.press(InputActions.SKIP)
	_steps(2)
	assert_false(_view.is_moving())
	assert_vec_almost(_view.eye(), Vector3(0.0, 1.6, -PlaceholderRail.DOORS_STOP), 0.01)
	_gaze(0.1)
	assert_true(_view.hud.marker(1) != null, "a choice with no default is not skipped")


func test_the_look_follows_mouse_and_stops_at_the_limit() -> void:
	await _start()
	_view.add_mouse(Vector2(-100.0, -50.0))
	_steps(1)
	assert_almost(rad_to_deg(_view.look.yaw), 12.0, 0.01, "mouse left looks left")
	assert_almost(rad_to_deg(_view.look.pitch), 6.0, 0.01, "mouse up looks up")
	SettingsService.set_value("gameplay/camera_invert_y", true)
	_view.add_mouse(Vector2(10000.0, -10000.0))
	_steps(1)
	assert_almost(rad_to_deg(_view.look.yaw), -70.0, 0.01)
	assert_almost(rad_to_deg(_view.look.pitch), -35.0, 0.01, "inverted, and no further than the limit")


func test_camera_shake_follows_its_comfort_setting_and_never_rolls() -> void:
	await _start()
	_view.add_shake(1.0, 0.5)
	var moved: float = 0.0
	for i: int in 20:
		_view.advance(STEP)
		moved = maxf(moved, absf(_view.camera.rotation.x) + absf(_view.camera.rotation.y))
		assert_almost(_view.camera.rotation.z, 0.0)
	assert_true(moved > 0.001, "it shakes")
	SettingsService.set_value("comfort/camera_shake", 0.0)
	_view.add_shake(1.0, 0.5)
	_view.advance(STEP)
	assert_vec_almost(_view.camera.rotation, Vector3.ZERO)


func test_the_line_grows_with_the_caption_size() -> void:
	await _start()
	_arrive()
	var normal: int = _view.hud.line_font_size()
	SettingsService.set_value("captions/size", 2.0)
	assert_eq(_view.hud.line_font_size(), normal * 2)
	SettingsService.set_value("captions/speaker_names", false)
	assert_eq(_view.hud.speaker_text(), "")


func test_names_over_close_things_do_not_overlap_in_large_text() -> void:
	SettingsService.set_value("captions/size", 2.0)
	await _start()
	_to_the_choice()
	_gaze(0.1)
	_steps(1)
	var left: Label = _view.hud.marker(0)
	var right: Label = _view.hud.marker(1)
	assert_false(Rect2(left.position, left.size).intersects(Rect2(right.position, right.size)), "%s and %s" % [left.get_rect(), right.get_rect()])
	assert_true(left.position.x < right.position.x, "left stays on the left")


func test_a_name_between_two_others_does_not_stop_them_being_moved_apart() -> void:
	SettingsService.set_value("captions/size", 2.0)
	await _start()
	var hud: RailHud = _view.hud
	# Left and right share a height; the third sits between them, lower down.
	hud.set_marker(0, "RAIL_OPEN_LEFT", Vector2(560.0, 300.0), false)
	hud.set_marker(1, "RAIL_OPEN_RIGHT", Vector2(720.0, 300.0), false)
	hud.set_marker(2, "RAIL_WAIT", Vector2(640.0, 450.0), false, true)
	assert_true(hud.marker(0).get_rect().intersects(hud.marker(1).get_rect()), "they start overlapped")
	hud.settle_markers()
	for pair: Array in [[0, 1], [0, 2], [1, 2]]:
		var a: Rect2 = hud.marker(pair[0]).get_rect()
		var b: Rect2 = hud.marker(pair[1]).get_rect()
		assert_false(a.intersects(b), "%s and %s" % [a, b])


func test_a_timed_choice_takes_its_default() -> void:
	var scene: RailSceneDef = PlaceholderRail.definition()
	var choice: ChoiceStep = scene.sequence.steps[4] as ChoiceStep
	choice.timeout = 2.0
	choice.default_index = 2
	assert_eq(scene.validate(), PackedStringArray())
	_rail.play(scene)
	await _physics(2)
	_to_the_choice()
	_gaze(0.1)
	_steps(60)
	assert_eq(_rail.sequencer.choice(PlaceholderRail.CHOICE), &"")
	_steps(70)
	assert_eq(_rail.sequencer.choice(PlaceholderRail.CHOICE), &"wait")
	assert_true(_view.hud.marker(0) == null, "the choice is gone")


func test_the_input_hint_names_the_bindings() -> void:
	await _start()
	_view.show_input_hint(InputActions.INTERACT)
	assert_true(_view.hud.hint_text().contains("E /"), _view.hud.hint_text())
	_view.hide_input_hint()
	assert_eq(_view.hud.hint_text(), "")


func test_playing_to_the_end_gives_the_screen_back() -> void:
	await _start()
	var reasons: Array = []
	_rail.finished.connect(func(reason: StringName) -> void: reasons.append(reason))
	_to_the_choice()
	_gaze(0.1)
	_look_at_answer(2)
	_gaze(2.0)
	_steps(2)
	assert_eq(_view.hud.line_text(), str(TranslationServer.translate("RAIL_LINE_WAIT")))
	_view.press(InputActions.INTERACT)
	_steps(2)
	assert_eq(reasons, [Sequencer.COMPLETED])
	assert_false(_view.is_open())
	assert_false(_view.hud.is_open())


func test_leaving_the_tree_stops_the_sequence() -> void:
	await _start()
	_root.remove_child(_rail)
	assert_false(_rail.sequencer.is_running())
	assert_false(_view.is_open())
	_rail.queue_free()


func _start() -> void:
	_rail.play(PlaceholderRail.definition())
	await _physics(2)


func _physics(count: int) -> void:
	for i: int in count:
		await (Engine.get_main_loop() as SceneTree).physics_frame


func _steps(count: int) -> void:
	for i: int in count:
		_rail.step(STEP)


# Steps until the walk ends and the resting view has turned.
func _arrive() -> void:
	var count: int = 0
	while _view.is_moving() and count < 900:
		_rail.step(STEP)
		count += 1
	_steps(60)


func _gaze(seconds: float) -> void:
	for i: int in int(round(seconds / STEP)):
		_view.look_step(STEP)


func _to_the_choice() -> void:
	_arrive()
	_view.press(InputActions.INTERACT)
	_steps(1)
	_arrive()
	_view.press(InputActions.INTERACT)
	_steps(2)


func _look_at_answer(index: int) -> void:
	_view.look_toward(_view.answer_object(index).position)


func _on_found(collectible_id: StringName) -> void:
	_found.append(collectible_id)


func _on_event(event_name: StringName, data: Dictionary) -> void:
	if event_name == RailStage.EVENT_EXAMINED:
		_events.append(data)
