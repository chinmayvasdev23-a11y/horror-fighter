extends TestCase
# S4.1: the Dread Director's tension model, profile, channels, comfort scaling
# and telegraph fairness mask (pure logic).


func _run(core: DreadDirectorCore, seconds: float) -> void:
	for i: int in int(round(seconds * 60.0)):
		core.advance(1.0 / 60.0)


func _flat_profile() -> DreadProfile:
	var p: DreadProfile = DreadProfile.new()
	p.phase_baselines = PackedFloat32Array([0.1, 0.3])
	p.low_hp_baseline = 0.0
	return p


func test_default_profile_is_valid() -> void:
	assert_empty(DreadProfile.new().validate())


func test_profile_validate_names_problems() -> void:
	var p: DreadProfile = DreadProfile.new()
	p.phase_baselines = PackedFloat32Array([1.5])
	p.relax_rate = 0.0
	p.channel_gains = {&"nonsense": 1.0}
	p.channel_curves = {&"warp": 3}
	var errors: PackedStringArray = p.validate()
	assert_eq(errors.size(), 4, str(errors))


func test_baseline_by_phase_and_boss_hp() -> void:
	var p: DreadProfile = DreadProfile.new()
	p.phase_baselines = PackedFloat32Array([0.1, 0.3])
	p.low_hp_baseline = 0.2
	assert_almost(p.baseline(0, 1.0), 0.1)
	assert_almost(p.baseline(1, 1.0), 0.3)
	assert_almost(p.baseline(5, 1.0), 0.3, 0.0001, "later phases use the last value")
	assert_almost(p.baseline(0, 0.0), 0.3, 0.0001, "the baseline rises as the boss weakens")


func test_starts_at_baseline_and_relaxes_toward_it() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	assert_almost(core.tension, 0.1)
	core.impulse(0.4)
	assert_almost(core.tension, 0.5)
	_run(core, 1.0)
	assert_almost(core.tension, 0.5 - 0.06, 0.002, "relaxes at relax_rate per second")
	_run(core, 30.0)
	assert_almost(core.tension, 0.1, 0.001, "settles on the baseline")


func test_calm_relaxes_faster() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.impulse(0.6)
	_run(core, 8.0)
	var t8: float = core.tension
	_run(core, 1.0)
	assert_almost(t8 - core.tension, 0.06 * 1.5, 0.003, "after calm_after the rate is multiplied")


func test_impulses_from_events() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.on_player_hit()
	assert_almost(core.tension, 0.18)
	core.on_near_miss()
	assert_almost(core.tension, 0.28)
	core.on_special_windup()
	assert_almost(core.tension, 0.53)
	core.on_heal()
	assert_almost(core.tension, 0.48)
	core.on_phase_changed(1)
	assert_almost(core.tension, 0.78)
	core.on_phase_changed(1)
	assert_almost(core.tension, 0.78, 0.0001, "the same phase again adds nothing")


func test_low_hp_impulse_fires_once_per_dip() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.set_player_hp(0.5)
	assert_almost(core.tension, 0.1)
	core.set_player_hp(0.25)
	assert_almost(core.tension, 0.25)
	core.set_player_hp(0.1)
	assert_almost(core.tension, 0.25, 0.0001, "not again while still low")
	core.set_player_hp(0.6)
	core.set_player_hp(0.2)
	assert_almost(core.tension, 0.4, 0.0001, "re-armed after rising above the line")


func test_peak_starts_refractory_period() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.impulse(0.8)
	assert_gt(core.tension, 0.85)
	assert_true(core.is_refractory())
	var t: float = core.tension
	core.on_player_hit()
	assert_almost(core.tension, t, 0.0001, "impulses are blocked while refractory")
	core.on_heal()
	assert_lt(core.tension, t, "a heal still lowers tension")
	_run(core, 6.1)
	assert_false(core.is_refractory(), "the period ends after refractory_time")
	var before: float = core.tension
	core.on_player_hit()
	assert_almost(core.tension, before + 0.08, 0.0001)


func test_tension_clamps_to_one() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.impulse(5.0)
	assert_almost(core.tension, 1.0)


func test_channels_follow_tension_gain_and_curve() -> void:
	var p: DreadProfile = _flat_profile()
	var curve: Curve = Curve.new()
	curve.add_point(Vector2(0.0, 0.0))
	curve.add_point(Vector2(1.0, 1.0))
	curve.bake()
	p.channel_gains = {&"grain": 0.5}
	p.channel_curves = {&"warp": curve}
	var core: DreadDirectorCore = DreadDirectorCore.new(p)
	core.impulse(0.4)
	assert_almost(core.channel(&"chromatic"), 0.5, 0.0001, "linear by default")
	assert_almost(core.channel(&"grain"), 0.25, 0.0001, "scaled by the gain")
	assert_almost(core.channel(&"warp"), 0.5, 0.02, "shaped by the curve")
	var all: Dictionary = core.channels()
	for name_: StringName in DreadProfile.CHANNELS:
		assert_has(all, name_)
	assert_almost(float(all[&"tension"]), 0.5)


func test_heartbeat_rate_in_bpm_rises_with_tension_and_low_hp() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.tension = 0.0
	assert_almost(core.channel(&"heartbeat_rate"), 62.0)
	core.tension = 1.0
	assert_almost(core.channel(&"heartbeat_rate"), 138.0)
	core.player_hp_ratio = 0.0
	assert_almost(core.channel(&"heartbeat_rate"), 158.0, 0.0001, "low HP adds the bonus")


func test_comfort_scales_camera_animation_and_ui_but_not_image() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	var settings: GameSettings = GameSettings.new()
	settings.set_value("comfort/fov_effects", 0.0)
	settings.set_value("comfort/uncanny_motion", 0.5)
	settings.set_value("comfort/warp", 0.0)
	core.apply_settings(settings)
	core.tension = 0.8
	assert_almost(core.channel(&"fov_breathing"), 0.0)
	assert_almost(core.channel(&"uncanny"), 0.4)
	assert_almost(core.channel(&"roll_drift"), 0.8)
	assert_almost(core.channel(&"warp"), 0.8, 0.0001, "image comfort is the distortion mixer's job")


func test_fairness_mask_during_telegraph() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.tension = 1.0
	core.refractory_left = 100.0
	core.profile.relax_rate = 0.0001
	core.open_telegraph(&"boss", 1.0)
	_run(core, 0.1)
	assert_almost(core.channel(&"whisper_density"), 0.0, 0.0001, "no fake telegraph audio")
	assert_almost(core.channel(&"whisper_gain"), 0.0)
	assert_almost(core.channel(&"ui_glitch"), 0.2, 0.01)
	assert_almost(core.channel(&"uncanny"), 0.2, 0.01)
	assert_almost(core.channel(&"warp"), 1.0, 0.01, "image masking stays with the mixer")
	core.close_telegraph(&"boss")
	_run(core, 0.1)
	assert_lt(core.channel(&"ui_glitch"), 0.5, "the return is slower than the drop")
	_run(core, 0.5)
	assert_almost(core.channel(&"ui_glitch"), 1.0, 0.01)
	assert_almost(core.channel(&"whisper_density"), 1.0, 0.01)


func test_weak_telegraph_keeps_more_uncanny_motion() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.tension = 1.0
	core.profile.relax_rate = 0.0001
	core.open_telegraph(&"boss", 0.5)
	_run(core, 0.2)
	assert_almost(core.channel(&"uncanny"), 0.6, 0.01, "D-33: strength 0.5 fades halfway to 20 %")
	core.open_telegraph(&"arm", 1.0)
	_run(core, 0.2)
	assert_almost(core.channel(&"uncanny"), 0.2, 0.01, "the strongest open telegraph counts")


func test_inactive_reads_zero_and_holds_tension() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.impulse(0.5)
	core.active = false
	_run(core, 5.0)
	assert_almost(core.tension, 0.6, 0.0001)
	assert_almost(core.channel(&"drone_gain"), 0.0)
	core.on_player_hit()
	assert_almost(core.tension, 0.6, 0.0001, "no impulses while off")
	assert_true(core.distortion_params().is_idle())


func test_start_encounter_resets() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.impulse(0.9)
	core.on_phase_changed(1)
	core.open_telegraph(&"boss")
	core.start_encounter(_flat_profile())
	assert_almost(core.tension, 0.1)
	assert_eq(core.phase_index, 0)
	assert_false(core.is_refractory())
	assert_false(core.is_telegraph_open())


func test_distortion_params_carry_image_channels_and_pulse() -> void:
	var core: DreadDirectorCore = DreadDirectorCore.new(_flat_profile())
	core.tension = 1.0
	var d: DistortionParams = core.distortion_params()
	assert_almost(d.vignette, 1.0)
	assert_almost(d.ghosting, 1.0)
	assert_almost(d.pulse_rate, 2.0)
