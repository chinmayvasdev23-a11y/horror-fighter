extends TestCase
# S5.8: the director node feeds the distortion stack's overlay (through the
# stack's comfort scales and telegraph mask) and the audio director's low-pass
# floors, loads the saved presets, and puts everything back when it leaves.

var _root: Node = null
var _stack: DistortionStack = null
var _director: PresentationModeDirector = null


func before_each() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	_root = Node.new()
	_root.name = "PresentationModeTest"
	root.add_child(_root)
	_stack = DistortionStack.new()
	_root.add_child(_stack)
	_stack.set_process(false)
	_director = PresentationModeDirector.new()
	_root.add_child(_director)
	_director.set_process(false)
	_director.distortion_stack = _stack
	# The audio director's real buses and backend are not part of this test.
	_director.drive_audio = false


func after_each() -> void:
	if _root != null:
		_root.get_parent().remove_child(_root)
		_root.queue_free()
		_root = null


func _settle(seconds: float) -> void:
	for i: int in int(round(seconds * 60.0)):
		_director.step(1.0 / 60.0)
		_stack.step(1.0 / 60.0)


func test_presets_load_from_the_content_folder() -> void:
	for id: StringName in PlaceholderPresentationModes.ids():
		assert_true(_director.controller.has_mode(id), "loaded " + id)
	assert_eq(_director.load_modes(PresentationModeDirector.MODE_DIR), 4)


func test_switching_a_mode_on_draws_it_and_off_clears_it() -> void:
	_stack.set_channels(DistortionParams.new())
	_settle(0.2)
	assert_false(_stack.is_drawing(), "nothing before a mode is on")
	assert_true(_director.set_mode(&"flashback", true, 0.5))
	_settle(0.6)
	assert_true(_stack.is_drawing())
	assert_almost(_stack.output.desaturation, 0.75, 0.01)
	assert_true(_director.set_mode(&"flashback", false, 0.5))
	_settle(0.7)
	assert_false(_stack.is_drawing(), "faded out")
	assert_true(_director.look.is_neutral())


func test_unknown_mode_is_refused() -> void:
	GameLog.mute(&"presentation")
	assert_false(_director.set_mode(&"no_such_mode", true))
	GameLog.mute(&"presentation", false)


func test_the_director_and_a_mode_show_the_larger_channel() -> void:
	_stack.set_channels(DistortionParams.from_dict({&"grain": 0.9, &"desaturation": 0.1}))
	_director.set_mode(&"flashback", true, 0.0)
	_settle(0.1)
	assert_almost(_stack.output.grain, 0.9, 0.01, "the director's grain is stronger than the mode's 0.35")
	assert_almost(_stack.output.desaturation, 0.75, 0.01, "the mode's desaturation is stronger")


func test_a_mode_with_no_vignette_leaves_the_directors_pulse_alone() -> void:
	var raw: DistortionParams = DistortionParams.from_dict({&"vignette": 0.5, &"pulse_rate": 1.7})
	_stack.set_channels(raw)
	_settle(0.1)
	assert_almost(_stack.output.pulse_rate, 1.7, 0.01)
	_director.set_mode(&"delusion", true, 0.0)
	_settle(0.1)
	assert_almost(_stack.output.pulse_rate, 1.7, 0.01, "the mode's 0.8 does not slow it")


func test_an_open_telegraph_cuts_a_modes_warp_and_ghosting() -> void:
	_director.set_mode(&"hallucination", true, 0.0)
	_settle(0.6)
	var warp_open: float = _stack.output.warp
	assert_almost(warp_open, 0.5, 0.01, "full warp with no telegraph")
	_stack.open_telegraph(&"boss")
	_settle(0.5)
	assert_almost(_stack.output.warp, 0.5 * DistortionMixer.TELEGRAPH_FACTOR, 0.01, "warp drops to 20 %")
	assert_almost(_stack.output.ghosting, 0.5 * DistortionMixer.TELEGRAPH_FACTOR, 0.01)
	assert_almost(_stack.output.chromatic, 0.6, 0.01, "other channels stay")
	_stack.close_telegraph(&"boss")


func test_comfort_master_zero_switches_a_mode_off_on_screen() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.set_value("comfort/distortion", 0.0)
	_stack.mixer.apply_settings(settings)
	_director.set_mode(&"dream", true, 0.0)
	_settle(0.2)
	assert_false(_stack.is_drawing(), "the comfort setting wins over the story")


func test_the_look_signal_fires_while_a_mode_fades() -> void:
	var seen: Array[float] = []
	_director.look_changed.connect(func(look: PresentationLook) -> void: seen.append(look.image.grain))
	_director.set_mode(&"flashback", true, 1.0)
	_settle(0.5)
	assert_gt(seen.size(), 10)
	assert_true(seen[seen.size() - 1] > seen[0], "grain rises with the fade")


func test_leaving_the_tree_clears_the_overlay() -> void:
	_director.set_mode(&"dream", true, 0.0)
	_settle(0.2)
	assert_true(_stack.is_drawing())
	_root.remove_child(_director)
	_stack.step(1.0 / 60.0)
	assert_false(_stack.is_drawing(), "the stack goes back to the director's own channels")
	_director.free()
	_director = null
