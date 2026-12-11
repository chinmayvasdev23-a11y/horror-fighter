extends TestCase
# S4.6 in a real scene tree: the stack hides itself when idle, feeds the
# shader the mixed channels, drops warp while a telegraph is open, and sits
# below the telegraph overlay and the HUD; the overlay draws highlights only
# for moves that glow.

var _root: Node = null
var _stack: DistortionStack = null
var _overlay: TelegraphOverlay = null


func before_each() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_root = Node.new()
	_root.name = "DistortionTest"
	tree.root.add_child(_root)
	_stack = DistortionStack.new()
	_root.add_child(_stack)
	_overlay = TelegraphOverlay.new()
	_root.add_child(_overlay)
	# Stepped by hand so the result does not depend on the headless loop speed.
	_stack.set_process(false)
	_overlay.set_process(false)


func after_each() -> void:
	if _root != null:
		_root.get_parent().remove_child(_root)
		_root.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame


func _cue(glow: bool, danger: TelegraphCue.Danger = TelegraphCue.Danger.NORMAL) -> TelegraphCue:
	var cue: TelegraphCue = TelegraphCue.new()
	cue.glow = glow
	cue.danger = danger
	cue.lead_time = 0.4
	return cue


func test_layers_stack_distortion_under_overlay_under_hud() -> void:
	assert_true(_stack.layer < _overlay.layer, "highlights draw over the distortion")
	assert_true(_overlay.layer < 20, "the HUD (layer 20) draws over both")


func test_idle_stack_draws_nothing() -> void:
	_stack.step(1.0 / 60.0)
	assert_false(_stack.is_drawing(), "no screen copy while every channel is 0")


func test_channels_reach_the_shader() -> void:
	_stack.set_channels(DistortionParams.from_dict({&"chromatic": 0.6, &"vignette": 0.8, &"desaturation": 0.3}))
	_stack.step(1.0 / 60.0)
	assert_true(_stack.is_drawing())
	assert_almost(float(_stack.shader_material.get_shader_parameter(&"chromatic")), 0.6, 0.0001)
	assert_almost(float(_stack.shader_material.get_shader_parameter(&"vignette")), 0.8, 0.0001)
	assert_almost(float(_stack.shader_material.get_shader_parameter(&"desaturation")), 0.3, 0.0001)


func test_open_telegraph_lowers_warp_in_the_shader_and_closing_restores_it() -> void:
	_stack.set_channels(DistortionParams.from_dict({&"warp": 1.0}))
	_stack.open_telegraph(&"boss")
	for i: int in 30:
		_stack.step(1.0 / 60.0)
	assert_almost(float(_stack.shader_material.get_shader_parameter(&"warp")), DistortionMixer.TELEGRAPH_FACTOR, 0.001)
	# Two telegraphs: the mask holds until both close.
	_stack.open_telegraph(&"twin")
	_stack.close_telegraph(&"boss")
	assert_eq(_stack.open_telegraph_count(), 1)
	for i: int in 30:
		_stack.step(1.0 / 60.0)
	assert_almost(float(_stack.shader_material.get_shader_parameter(&"warp")), DistortionMixer.TELEGRAPH_FACTOR, 0.001)
	_stack.close_telegraph(&"twin")
	for i: int in 60:
		_stack.step(1.0 / 60.0)
	assert_almost(float(_stack.shader_material.get_shader_parameter(&"warp")), 1.0, 0.001)


func test_pulse_advances_in_real_seconds_and_stays_in_range() -> void:
	_stack.set_channels(DistortionParams.from_dict({&"vignette": 1.0, &"pulse_rate": 1.0}))
	var low: float = 1.0
	var high: float = 0.0
	for i: int in 120:
		_stack.step(1.0 / 60.0)
		low = minf(low, _stack.pulse_value())
		high = maxf(high, _stack.pulse_value())
	assert_between(low, 0.0, 0.05)
	assert_between(high, 0.95, 1.0)


func test_comfort_setting_change_reaches_the_mixer() -> void:
	var before: bool = SettingsService.get_bool("comfort/photosensitivity_mode")
	SettingsService.set_value("comfort/photosensitivity_mode", true)
	assert_eq(_stack.mixer.level, FlashLimiter.Level.PHOTOSENSITIVE)
	SettingsService.set_value("comfort/photosensitivity_mode", before)
	assert_eq(_stack.mixer.level, FlashLimiter.Level.NORMAL if not SettingsService.get_bool("comfort/flash_reduction") else FlashLimiter.Level.REDUCED)


func test_overlay_only_draws_moves_that_glow() -> void:
	assert_false(_overlay.open(&"a", _cue(false), Vector2(100, 100)), "no glow, no highlight")
	assert_eq(_overlay.highlight_count(), 0)
	assert_true(_overlay.open(&"a", _cue(true), Vector2(100, 100)))
	assert_eq(_overlay.highlight_count(), 1)


func test_overlay_highlight_follows_and_expires_at_the_hit() -> void:
	_overlay.open(&"a", _cue(true, TelegraphCue.Danger.PERILOUS), Vector2(10, 10))
	_overlay.move_to(&"a", Vector2(50, 60))
	assert_eq(_overlay.get_highlight(&"a").point, Vector2(50, 60))
	_overlay.advance(0.4)
	assert_true(_overlay.has_highlight(&"a"), "still fading after the first active frame")
	_overlay.advance(TelegraphHighlight.FADE_OUT + 0.01)
	assert_false(_overlay.has_highlight(&"a"))


func test_overlay_close_fades_instead_of_cutting() -> void:
	_overlay.open(&"a", _cue(true), Vector2(10, 10))
	_overlay.advance(0.1)
	_overlay.close(&"a")
	assert_true(_overlay.has_highlight(&"a"))
	_overlay.advance(TelegraphHighlight.FADE_OUT + 0.01)
	assert_false(_overlay.has_highlight(&"a"))


func test_screen_point_behind_the_camera_is_infinite() -> void:
	var camera: Camera3D = Camera3D.new()
	_root.add_child(camera)
	var behind: Vector2 = TelegraphOverlay.screen_point_of(camera, Vector3(0.0, 0.0, 5.0))
	assert_false(is_finite(behind.x), "camera looks down -Z, so +Z is behind it")
	var ahead: Vector2 = TelegraphOverlay.screen_point_of(camera, Vector3(0.0, 0.0, -5.0))
	assert_true(is_finite(ahead.x))
	assert_eq(TelegraphOverlay.screen_point_of(null, Vector3.ZERO), Vector2(INF, INF))
