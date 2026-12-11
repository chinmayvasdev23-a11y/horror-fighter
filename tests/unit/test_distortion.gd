extends TestCase
# S4.6: the distortion channels, comfort scaling and the telegraph fairness
# mask (pure logic), the shader's parameters, and the telegraph highlight.

const UNIFORMS := [
	"chromatic", "warp", "vignette", "desaturation", "grain", "scanlines",
	"pulse", "pulse_depth", "wave_phase", "grain_seed",
]


func _full() -> DistortionParams:
	return DistortionParams.from_dict({
		&"chromatic": 1.0, &"warp": 1.0, &"vignette": 1.0, &"desaturation": 1.0,
		&"grain": 1.0, &"scanlines": 1.0, &"ghosting": 1.0, &"pulse_rate": 5.0,
	})


func _settle(mixer: DistortionMixer, seconds: float) -> void:
	for i: int in int(seconds * 60.0):
		mixer.advance(1.0 / 60.0)


func test_params_clamp_and_copy() -> void:
	var p: DistortionParams = DistortionParams.from_dict({&"warp": 3.0, &"grain": -1.0, &"pulse_rate": 1.5})
	assert_almost(p.warp, 1.0)
	assert_almost(p.grain, 0.0)
	var c: DistortionParams = p.copy()
	c.warp = 0.2
	assert_almost(p.warp, 1.0, 0.0001, "a copy is independent")
	assert_almost(c.pulse_rate, 1.5)


func test_idle_ignores_ghosting_which_is_not_drawn_yet() -> void:
	var p: DistortionParams = DistortionParams.new()
	assert_true(p.is_idle())
	p.ghosting = 1.0
	assert_true(p.is_idle(), "ghosting alone draws nothing today")
	p.grain = 0.2
	assert_false(p.is_idle())


func test_shader_loads_and_declares_every_parameter() -> void:
	var shader: Shader = load(DistortionStack.SHADER_PATH) as Shader
	assert_not_null(shader)
	assert_eq(shader.get_mode(), Shader.MODE_CANVAS_ITEM)
	assert_true(shader.code.contains("hint_screen_texture"), "reads the screen texture")
	for name_: String in UNIFORMS:
		assert_true(shader.code.contains("uniform float " + name_), "uniform " + name_)


func test_mix_without_comfort_changes_passes_channels_through() -> void:
	var mixer: DistortionMixer = DistortionMixer.new()
	var out: DistortionParams = mixer.mix(_full())
	assert_almost(out.chromatic, 1.0)
	assert_almost(out.warp, 1.0)
	assert_almost(out.ghosting, 1.0)


func test_comfort_scales_apply_per_channel_and_master() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.set_value("comfort/distortion", 0.5)
	settings.set_value("comfort/warp", 0.5)
	settings.set_value("comfort/chromatic", 0.0)
	var mixer: DistortionMixer = DistortionMixer.new()
	mixer.apply_settings(settings)
	var out: DistortionParams = mixer.mix(_full())
	assert_almost(out.warp, 0.25, 0.0001, "master 0.5 x warp 0.5")
	assert_almost(out.chromatic, 0.0, 0.0001, "chromatic turned off")
	assert_almost(out.desaturation, 0.5, 0.0001, "only the master applies")
	assert_almost(out.scanlines, 0.5, 0.0001)


func test_master_zero_turns_everything_off() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.set_value("comfort/distortion", 0.0)
	var mixer: DistortionMixer = DistortionMixer.new()
	mixer.apply_settings(settings)
	assert_true(mixer.mix(_full()).is_idle())


func test_telegraph_drops_warp_and_ghosting_to_twenty_percent_only() -> void:
	var mixer: DistortionMixer = DistortionMixer.new()
	mixer.set_telegraph_open(true)
	_settle(mixer, 0.5)
	var out: DistortionParams = mixer.mix(_full())
	assert_almost(out.warp, 0.2, 0.0001)
	assert_almost(out.ghosting, 0.2, 0.0001)
	assert_almost(out.chromatic, 1.0, 0.0001, "other channels are not masked")
	assert_almost(out.vignette, 1.0, 0.0001)


func test_mask_falls_fast_and_returns_slowly() -> void:
	var mixer: DistortionMixer = DistortionMixer.new()
	mixer.set_telegraph_open(true)
	_settle(mixer, DistortionMixer.MASK_FALL_TIME + 0.02)
	assert_almost(mixer.mask, DistortionMixer.TELEGRAPH_FACTOR, 0.0001, "in place within the fall time")
	mixer.set_telegraph_open(false)
	_settle(mixer, DistortionMixer.MASK_RISE_TIME * 0.5)
	assert_between(mixer.mask, 0.3, 0.9, "halfway back after half the rise time")
	_settle(mixer, DistortionMixer.MASK_RISE_TIME)
	assert_almost(mixer.mask, 1.0, 0.0001)


func test_mask_applies_after_comfort_so_it_never_exceeds_it() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.set_value("comfort/warp", 0.5)
	var mixer: DistortionMixer = DistortionMixer.new()
	mixer.apply_settings(settings)
	mixer.set_telegraph_open(true)
	_settle(mixer, 0.5)
	assert_almost(mixer.mix(_full()).warp, 0.1, 0.0001, "0.5 x 0.2")


func test_pulse_rate_is_capped_by_comfort_level() -> void:
	var mixer: DistortionMixer = DistortionMixer.new()
	assert_almost(mixer.mix(_full()).pulse_rate, 2.0)
	var settings: GameSettings = GameSettings.new()
	settings.set_value("comfort/flash_reduction", true)
	mixer.apply_settings(settings)
	assert_almost(mixer.mix(_full()).pulse_rate, 1.5)
	settings.set_value("comfort/photosensitivity_mode", true)
	mixer.apply_settings(settings)
	assert_almost(mixer.mix(_full()).pulse_rate, 1.0)
	assert_almost(mixer.pulse_depth(), 0.15)
	assert_almost(mixer.mix(_full()).grain, 0.5, 0.0001, "grain halves")


func test_pulse_rate_stays_under_the_flash_limit_at_every_level() -> void:
	for level: FlashLimiter.Level in DistortionMixer.LEVELS:
		var limits: Dictionary = DistortionMixer.LEVELS[level]
		var cap: float = float(limits["max_pulse"])
		assert_true(cap <= 3.0, "no more than 3 pulses a second")
		assert_true(cap <= float(FlashLimiter.LIMITS[level]["per_second"]) + 1.0, "close to the flash limiter's rate")


func test_highlight_closes_in_and_fades_out() -> void:
	var h: TelegraphHighlight = TelegraphHighlight.new()
	h.lead_time = 0.5
	assert_almost(h.radius(), TelegraphHighlight.START_RADIUS)
	assert_almost(h.alpha(), 0.0)
	h.elapsed = 0.25
	assert_between(h.alpha(), 0.45, 0.55)
	h.elapsed = 0.5
	assert_almost(h.radius(), TelegraphHighlight.END_RADIUS)
	assert_almost(h.alpha(), 1.0)
	assert_false(h.is_finished())
	h.elapsed = 0.5 + TelegraphHighlight.FADE_OUT * 0.5
	assert_between(h.alpha(), 0.45, 0.55)
	h.elapsed = 0.5 + TelegraphHighlight.FADE_OUT
	assert_true(h.is_finished())


func test_highlight_alpha_never_flickers() -> void:
	var h: TelegraphHighlight = TelegraphHighlight.new()
	h.lead_time = 0.45
	var last: float = -1.0
	var peaked: bool = false
	for i: int in 60:
		h.elapsed = float(i) / 60.0 * 0.8
		var a: float = h.alpha()
		if h.elapsed < h.lead_time:
			assert_true(a >= last, "rises up to the hit")
		else:
			if peaked:
				assert_true(a <= last + 0.0001, "only falls after the hit")
			peaked = true
		last = a
	assert_true(peaked)


func test_highlight_reduced_cap_and_danger_looks() -> void:
	var h: TelegraphHighlight = TelegraphHighlight.new()
	h.lead_time = 0.4
	h.elapsed = 0.4
	assert_almost(h.alpha(true), TelegraphHighlight.REDUCED_CAP)
	assert_eq(h.ring_count(), 1)
	assert_false(h.has_sigil())
	h.danger = TelegraphCue.Danger.HEAVY
	assert_eq(h.ring_count(), 2)
	h.danger = TelegraphCue.Danger.PERILOUS
	assert_true(h.has_sigil())
	assert_ne(h.color(), TelegraphHighlight.new().color())
