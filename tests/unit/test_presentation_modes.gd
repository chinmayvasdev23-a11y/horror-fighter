extends TestCase
# S5.8: the PresentationMode resource and its four presets, the controller's
# fades and blending, the stack overlay, and the audio low-pass floors.


func before_each() -> void:
	# The tests add bad modes and switch on unknown ones on purpose.
	GameLog.mute(&"presentation")


func after_each() -> void:
	GameLog.mute(&"presentation", false)


func _mode(id: StringName, image: Dictionary = {}) -> PresentationMode:
	var m: PresentationMode = PresentationMode.new()
	m.mode_id = id
	m.name_key = "TEST_" + String(id).to_upper()
	m.default_fade = 1.0
	m.image = image
	return m


func _controller(modes: Array) -> PresentationModeController:
	var c: PresentationModeController = PresentationModeController.new()
	assert_eq(c.add_modes(modes), modes.size(), "every test mode is added")
	return c


func _run(c: PresentationModeController, seconds: float) -> void:
	for i: int in int(round(seconds * 60.0)):
		c.advance(1.0 / 60.0)


# --- Data -------------------------------------------------------------------

func test_the_four_presets_are_valid_and_named_after_their_files() -> void:
	var modes: Array[PresentationMode] = PlaceholderPresentationModes.all_modes()
	assert_eq(modes.size(), 4)
	for m: PresentationMode in modes:
		assert_empty(m.validate(), "%s: %s" % [m.mode_id, str(m.validate())])
		assert_true(PlaceholderPresentationModes.ids().has(m.mode_id))


func test_saved_presets_load_and_match_the_code_built_ones() -> void:
	for id: StringName in PlaceholderPresentationModes.ids():
		var path: String = PlaceholderPresentationModes.path_of(id)
		var loaded: PresentationMode = load(path) as PresentationMode
		assert_not_null(loaded, "loads " + path)
		if loaded == null:
			continue
		assert_eq(loaded.mode_id, id)
		assert_empty(loaded.validate())
		for m: PresentationMode in PlaceholderPresentationModes.all_modes():
			if m.mode_id == id:
				assert_eq(loaded.image, m.image, "%s: image matches (re-run export_placeholders)" % id)
				assert_eq(loaded.bus_muffle, m.bus_muffle, "%s: muffle matches" % id)
				assert_almost(loaded.panel_saturation, m.panel_saturation)


func test_every_preset_name_key_has_an_english_line() -> void:
	var text: String = FileAccess.get_file_as_string("res://locale/en.po")
	for m: PresentationMode in PlaceholderPresentationModes.all_modes():
		assert_true(text.contains('msgid "%s"' % m.name_key), "en.po has " + m.name_key)


func test_presets_stay_inside_the_comfort_limits() -> void:
	for m: PresentationMode in PlaceholderPresentationModes.all_modes():
		assert_true(m.image_value(&"pulse_rate") <= PresentationMode.MAX_PULSE_RATE, "%s pulse rate" % m.mode_id)
		assert_true(m.image_value(&"warp") <= 0.6, "%s warp stays moderate" % m.mode_id)
		assert_true(m.image_value(&"ghosting") <= 0.6, "%s ghosting stays moderate" % m.mode_id)
		for bus: Variant in m.bus_muffle.keys():
			assert_true(float(m.bus_muffle[bus]) >= PresentationMode.MIN_MUFFLE_HZ, "%s keeps speech readable" % m.mode_id)


func test_presets_are_different_from_each_other() -> void:
	var seen: Dictionary = {}
	for m: PresentationMode in PlaceholderPresentationModes.all_modes():
		var key: String = str(m.image) + str(m.bus_muffle) + str(m.panel_tint)
		assert_false(seen.has(key), "%s differs from the others" % m.mode_id)
		seen[key] = true


func test_validate_names_every_kind_of_problem() -> void:
	var m: PresentationMode = PresentationMode.new()
	m.default_fade = -1.0
	m.image = {&"nonsense": 0.5, &"warp": 1.5, &"pulse_rate": 9.0, &"grain": "x"}
	m.bus_muffle = {&"UI": 2000.0, &"Music": 50.0, &"SFX": 30000.0}
	m.panel_saturation = 3.0
	m.panel_line_boil = 2.0
	m.ui_tint = Color(1.0, 1.0, 1.0, 0.9)
	m.ui_glitch = 0.9
	var errors: PackedStringArray = m.validate()
	# id, name, fade, 4 image problems, 3 muffle problems, saturation, boil, tint, glitch
	assert_eq(errors.size(), 14, str(errors))


func test_a_mode_that_changes_nothing_is_rejected() -> void:
	var m: PresentationMode = _mode(&"blank")
	assert_true(m.is_empty())
	assert_false(m.validate().is_empty())
	var c: PresentationModeController = PresentationModeController.new()
	assert_false(c.add_mode(m))
	assert_false(c.add_mode(null))
	assert_false(c.has_mode(&"blank"))


func test_image_params_copy_the_channels_and_leave_pulse_zero_when_unset() -> void:
	var p: DistortionParams = _mode(&"a", {&"warp": 0.4}).image_params()
	assert_almost(p.warp, 0.4)
	assert_almost(p.pulse_rate, 0.0, 0.0001, "no pulse of its own")
	var q: DistortionParams = _mode(&"b", {&"vignette": 0.4, &"pulse_rate": 1.5}).image_params()
	assert_almost(q.pulse_rate, 1.5)


# --- Controller: fades --------------------------------------------------------

func test_unknown_mode_is_refused() -> void:
	var c: PresentationModeController = _controller([_mode(&"a", {&"warp": 0.5})])
	assert_false(c.set_mode(&"missing", true))
	assert_true(c.is_idle())


func test_fade_in_is_linear_and_uses_the_default_fade() -> void:
	var c: PresentationModeController = _controller([_mode(&"a", {&"grain": 1.0})])
	assert_true(c.set_mode(&"a", true))
	assert_true(c.is_on(&"a"))
	assert_almost(c.weight_of(&"a"), 0.0)
	_run(c, 0.5)
	assert_almost(c.weight_of(&"a"), 0.5, 0.02, "half way after half the default fade")
	_run(c, 0.6)
	assert_almost(c.weight_of(&"a"), 1.0, 0.0001)


func test_explicit_fade_zero_is_immediate_both_ways() -> void:
	var c: PresentationModeController = _controller([_mode(&"a", {&"grain": 1.0})])
	c.set_mode(&"a", true, 0.0)
	assert_almost(c.weight_of(&"a"), 1.0)
	assert_almost(c.look().image.grain, 1.0)
	c.set_mode(&"a", false, 0.0)
	assert_true(c.is_idle(), "forgotten once it is off")
	assert_true(c.look().is_neutral())


func test_fade_out_runs_down_and_the_mode_is_dropped() -> void:
	var c: PresentationModeController = _controller([_mode(&"a", {&"grain": 1.0})])
	c.set_mode(&"a", true, 0.0)
	c.set_mode(&"a", false, 2.0)
	assert_false(c.is_on(&"a"), "asked to be off")
	assert_gt(c.weight_of(&"a"), 0.99, "but still showing")
	_run(c, 1.0)
	assert_almost(c.weight_of(&"a"), 0.5, 0.02)
	_run(c, 1.1)
	assert_true(c.is_idle())
	assert_empty(c.active_ids())


func test_switching_off_a_mode_that_is_not_on_does_nothing() -> void:
	var c: PresentationModeController = _controller([_mode(&"a", {&"grain": 1.0})])
	assert_true(c.set_mode(&"a", false))
	assert_true(c.is_idle())


func test_turning_back_on_during_a_fade_out_continues_from_where_it_is() -> void:
	var c: PresentationModeController = _controller([_mode(&"a", {&"grain": 1.0})])
	c.set_mode(&"a", true, 0.0)
	c.set_mode(&"a", false, 1.0)
	_run(c, 0.5)
	var mid: float = c.weight_of(&"a")
	c.set_mode(&"a", true, 1.0)
	assert_almost(c.weight_of(&"a"), mid, 0.0001, "no jump")
	_run(c, 1.1)
	assert_almost(c.weight_of(&"a"), 1.0, 0.0001)


func test_clear_turns_everything_off() -> void:
	var c: PresentationModeController = _controller([_mode(&"a", {&"grain": 1.0}), _mode(&"b", {&"warp": 0.5})])
	c.set_mode(&"a", true, 0.0)
	c.set_mode(&"b", true, 0.0)
	c.clear(0.0)
	assert_true(c.is_idle())
	c.set_mode(&"a", true, 0.0)
	c.clear(1.0)
	assert_false(c.is_on(&"a"))
	_run(c, 1.1)
	assert_true(c.is_idle())


func test_active_ids_keep_the_order_modes_were_switched_on() -> void:
	var c: PresentationModeController = _controller([_mode(&"a", {&"grain": 1.0}), _mode(&"b", {&"warp": 0.5})])
	c.set_mode(&"b", true, 0.0)
	c.set_mode(&"a", true, 0.0)
	assert_eq(c.active_ids(), [&"b", &"a"] as Array[StringName])


# --- Controller: blending -----------------------------------------------------

func test_image_channels_scale_by_weight() -> void:
	var c: PresentationModeController = _controller([_mode(&"a", {&"grain": 0.8, &"vignette": 0.4})])
	c.set_mode(&"a", true, 1.0)
	_run(c, 0.5)
	var look: PresentationLook = c.look()
	assert_almost(look.image.grain, 0.4, 0.02)
	assert_almost(look.image.vignette, 0.2, 0.02)
	assert_almost(look.image.warp, 0.0)


func test_two_modes_show_the_larger_image_value_not_the_sum() -> void:
	var c: PresentationModeController = _controller([
		_mode(&"a", {&"grain": 0.8, &"warp": 0.1}),
		_mode(&"b", {&"grain": 0.3, &"warp": 0.6, &"pulse_rate": 1.2}),
	])
	c.set_mode(&"a", true, 0.0)
	c.set_mode(&"b", true, 0.0)
	var look: PresentationLook = c.look()
	assert_almost(look.image.grain, 0.8)
	assert_almost(look.image.warp, 0.6)
	assert_almost(look.image.pulse_rate, 1.2)


func test_blend_does_not_depend_on_the_order() -> void:
	var modes: Array = PlaceholderPresentationModes.all_modes()
	var forward: PresentationModeController = _controller(modes)
	var backward: PresentationModeController = _controller(modes)
	for id: StringName in [&"flashback", &"dream", &"delusion"]:
		forward.set_mode(id, true, 0.0)
	for id: StringName in [&"delusion", &"dream", &"flashback"]:
		backward.set_mode(id, true, 0.0)
	var a: PresentationLook = forward.look()
	var b: PresentationLook = backward.look()
	for channel: StringName in DistortionParams.CHANNELS:
		assert_almost(a.image.get_channel(channel), b.image.get_channel(channel), 0.0001, String(channel))
	assert_eq(a.bus_muffle, b.bus_muffle)
	assert_almost(a.panel_saturation, b.panel_saturation, 0.0001)
	assert_almost(a.panel_tint.r, b.panel_tint.r, 0.0001)
	assert_almost(a.ui_tint.b, b.ui_tint.b, 0.0001)


func test_muffle_moves_in_octaves_and_the_lowest_cutoff_wins() -> void:
	var a: PresentationMode = _mode(&"a")
	a.bus_muffle = {&"Music": 5000.0, &"SFX": 2000.0}
	var b: PresentationMode = _mode(&"b")
	b.bus_muffle = {&"Music": 1000.0}
	var c: PresentationModeController = _controller([a, b])
	c.set_mode(&"a", true, 0.0)
	var look: PresentationLook = c.look()
	assert_almost(float(look.bus_muffle[&"Music"]), 5000.0, 0.5)
	assert_almost(float(look.bus_muffle[&"SFX"]), 2000.0, 0.5)
	assert_false(look.bus_muffle.has(&"Voice"), "only muffled buses are listed")
	c.set_mode(&"b", true, 0.0)
	assert_almost(float(c.look().bus_muffle[&"Music"]), 1000.0, 0.5, "the lowest cutoff wins")
	c.set_mode(&"b", false, 0.0)
	c.set_mode(&"a", false, 2.0)
	_run(c, 1.0)
	var half: float = float(c.look().bus_muffle[&"SFX"])
	var expected: float = AudioBusSetup.LOWPASS_OPEN_HZ * pow(2000.0 / AudioBusSetup.LOWPASS_OPEN_HZ, 0.5)
	assert_almost(half, expected, 5.0, "half weight is half way in log steps")


func test_tints_average_by_strength_and_saturation_multiplies() -> void:
	var a: PresentationMode = _mode(&"a", {&"grain": 0.1})
	a.panel_tint = Color(1.0, 0.0, 0.0, 0.4)
	a.panel_saturation = 0.5
	var b: PresentationMode = _mode(&"b", {&"grain": 0.1})
	b.panel_tint = Color(0.0, 0.0, 1.0, 0.4)
	b.panel_saturation = 0.5
	var c: PresentationModeController = _controller([a, b])
	c.set_mode(&"a", true, 0.0)
	var one: PresentationLook = c.look()
	assert_almost(one.panel_tint.r, 1.0)
	assert_almost(one.panel_tint.a, 0.4)
	assert_almost(one.panel_saturation, 0.5)
	c.set_mode(&"b", true, 0.0)
	var both: PresentationLook = c.look()
	assert_almost(both.panel_tint.r, 0.5, 0.0001)
	assert_almost(both.panel_tint.b, 0.5, 0.0001)
	assert_almost(both.panel_tint.a, 0.4, 0.0001, "strength is the largest, not the sum")
	assert_almost(both.panel_saturation, 0.25, 0.0001)


func test_ui_and_panel_style_scale_by_weight() -> void:
	var a: PresentationMode = _mode(&"a", {&"grain": 0.1})
	a.ui_glitch = 0.4
	a.panel_line_boil = 0.8
	a.ui_tint = Color(0.0, 1.0, 0.0, 0.4)
	var c: PresentationModeController = _controller([a])
	c.set_mode(&"a", true, 1.0)
	_run(c, 0.5)
	var look: PresentationLook = c.look()
	assert_almost(look.ui_glitch, 0.2, 0.01)
	assert_almost(look.panel_line_boil, 0.4, 0.02)
	assert_almost(look.ui_tint.a, 0.2, 0.01)
	assert_almost(look.ui_tint.g, 1.0, 0.0001)


func test_neutral_look_when_nothing_is_on() -> void:
	var c: PresentationModeController = _controller(PlaceholderPresentationModes.all_modes())
	assert_true(c.look().is_neutral())
	c.set_mode(&"dream", true, 0.0)
	assert_false(c.look().is_neutral())


func test_replacing_a_mode_with_the_same_id_uses_the_new_values() -> void:
	var c: PresentationModeController = _controller([_mode(&"a", {&"grain": 0.2})])
	c.add_mode(_mode(&"a", {&"grain": 0.9}))
	c.set_mode(&"a", true, 0.0)
	assert_almost(c.look().image.grain, 0.9)


# --- Overlay and fairness mask (D-22) -------------------------------------------

func test_max_with_takes_the_larger_channel_and_pulse() -> void:
	var a: DistortionParams = DistortionParams.from_dict({&"warp": 0.2, &"grain": 0.9, &"pulse_rate": 1.0})
	var b: DistortionParams = DistortionParams.from_dict({&"warp": 0.7, &"grain": 0.1, &"pulse_rate": 0.0})
	var m: DistortionParams = a.max_with(b)
	assert_almost(m.warp, 0.7)
	assert_almost(m.grain, 0.9)
	assert_almost(m.pulse_rate, 1.0, 0.0001, "a quiet overlay never slows the director's pulse")
	assert_almost(a.warp, 0.2, 0.0001, "the inputs are untouched")


func test_a_mode_cannot_get_past_the_telegraph_mask() -> void:
	var mixer: DistortionMixer = DistortionMixer.new()
	var overlay: DistortionParams = DistortionParams.from_dict({&"warp": 1.0, &"ghosting": 1.0, &"chromatic": 0.5})
	var raw: DistortionParams = DistortionParams.new().max_with(overlay)
	mixer.set_telegraph_open(true)
	for i: int in 60:
		mixer.advance(1.0 / 60.0)
	var out: DistortionParams = mixer.mix(raw)
	assert_almost(out.warp, DistortionMixer.TELEGRAPH_FACTOR, 0.0001, "warp is cut to 20 % whoever asks for it")
	assert_almost(out.ghosting, DistortionMixer.TELEGRAPH_FACTOR, 0.0001)
	assert_almost(out.chromatic, 0.5, 0.0001)


# --- Audio low-pass floors ------------------------------------------------------

func test_muffle_floors_set_and_release_the_bus_filter() -> void:
	var backend: NullAudioBackend = NullAudioBackend.new()
	var core: AudioDirectorCore = AudioDirectorCore.new(backend, RandomNumberGenerator.new())
	core.set_muffle_floors({&"Music": 3000.0, &"SFX": 25000.0})
	assert_almost(float(backend.muffles[&"Music"]), 3000.0, 1.0)
	assert_false(backend.muffles.has(&"SFX"), "an open cutoff asks for nothing")
	core.set_muffle_floors({})
	assert_almost(float(backend.muffles[&"Music"]), AudioBusSetup.LOWPASS_OPEN_HZ, 0.01, "released")


func test_a_voice_binding_and_a_floor_share_a_bus_the_lowest_wins() -> void:
	var backend: NullAudioBackend = NullAudioBackend.new()
	var core: AudioDirectorCore = AudioDirectorCore.new(backend, RandomNumberGenerator.new())
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	wav.data = PackedByteArray([0, 0, 0, 0])
	var def: AudioEventDefinition = AudioEventDefinition.new()
	def.event_id = &"muffled"
	def.bus = &"Music"
	def.streams.append(wav)
	var b: AudioParamBinding = AudioParamBinding.new()
	b.param = &"duck"
	b.target = AudioParamBinding.Target.LOWPASS_HZ
	b.out_min = AudioBusSetup.LOWPASS_OPEN_HZ
	b.out_max = 1000.0
	def.bindings.append(b)
	core.register(def)
	var handle: int = core.post(&"muffled")
	core.set_param(&"duck", 1.0)
	core.set_muffle_floors({&"Music": 3000.0})
	assert_almost(float(backend.muffles[&"Music"]), 1000.0, 1.0, "the voice is lower")
	core.stop(handle)
	assert_almost(float(backend.muffles[&"Music"]), 3000.0, 1.0, "the floor stays when the voice goes")
	core.set_muffle_floors({})
	assert_almost(float(backend.muffles[&"Music"]), AudioBusSetup.LOWPASS_OPEN_HZ, 0.01)
