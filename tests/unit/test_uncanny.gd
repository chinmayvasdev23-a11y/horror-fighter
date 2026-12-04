extends TestCase
# Uncanny layers and the telegraph guard (D-14).


func test_tremor_is_bounded() -> void:
	for i: int in 200:
		var o: Vector3 = TremorModifier.offset(float(i) * 0.013, 7, 2.5, 11.0)
		assert_lt(absf(o.x), 2.5001)
		assert_lt(absf(o.y), 2.5001)
		assert_lt(absf(o.z), 2.5001)


func test_breath_drift_varies_slowly() -> void:
	var a: Vector3 = BreathDriftModifier.angles(1.0, Vector3(3, 1.5, 1), Vector3(3.7, 5.3, 7.1), 0.0)
	var b: Vector3 = BreathDriftModifier.angles(1.0 + 1.0 / 60.0, Vector3(3, 1.5, 1), Vector3(3.7, 5.3, 7.1), 0.0)
	assert_lt((a - b).length(), 0.2, "under 0.2 degrees per frame")
	assert_lt(absf(a.x), 3.0001)


func test_step_hold_refresh_cadence() -> void:
	assert_false(StepHoldModifier.should_refresh(1.0 / 60.0, 2, 1.0 / 60.0))
	assert_true(StepHoldModifier.should_refresh(2.0 / 60.0, 2, 1.0 / 60.0))


func test_snap_envelope() -> void:
	assert_almost(SnapModifier.envelope(0.0, 0.35), 1.0)
	assert_almost(SnapModifier.envelope(0.35, 0.35), 0.0)
	assert_gt(SnapModifier.envelope(0.1, 0.35), SnapModifier.envelope(0.2, 0.35))


func test_guard_fades_before_first_active_frame() -> void:
	var a: ActionDefinition = PlaceholderMoves.dummy_thrust()
	var first: float = a.first_active_time()
	assert_almost(TelegraphGuard.target_weight(a, 0.0, 0.1, 0.2), 1.0)
	assert_almost(TelegraphGuard.target_weight(a, first - 0.05, 0.1, 0.2), 0.5, 0.001)
	assert_almost(TelegraphGuard.target_weight(a, first, 0.1, 0.2), 0.0)
	var last: float = TelegraphGuard.last_active_end(a)
	assert_almost(TelegraphGuard.target_weight(a, last, 0.1, 0.2), 0.0)
	assert_almost(TelegraphGuard.target_weight(a, last + 0.1, 0.1, 0.2), 0.5, 0.001)
	assert_almost(TelegraphGuard.target_weight(null, 0.0, 0.1, 0.2), 1.0)


func test_guard_frees_weapon_bones_in_wind_up() -> void:
	var a: ActionDefinition = PlaceholderMoves.dummy_thrust()
	var guard: TelegraphGuard = TelegraphGuard.new()
	var mod: TremorModifier = TremorModifier.new()
	var mods: Array[UncannyModifier] = [mod]
	guard.update(a, 0.05)
	guard.apply_to(mods)
	assert_almost(mod.weight_for("hand_r"), 0.0, 0.0001, "weapon hand left alone in the wind-up")
	assert_gt(mod.weight_for("head"), 0.0)
	guard.update(null, 0.0)
	guard.apply_to(mods)
	assert_almost(mod.weight_for("hand_r"), 1.0)
	mod.free()


func test_dread_scale_multiplies() -> void:
	var mod: BreathDriftModifier = BreathDriftModifier.new()
	mod.intensity = 0.5
	mod.dread_scale = 2.0
	assert_almost(mod.weight_for("chest"), 1.0)
	mod.free()


func test_hard_to_read_moves_fade_less() -> void:
	# D-33: strength below 1 keeps a floor of (1 - strength); timing is unchanged.
	var a: ActionDefinition = PlaceholderMoves.dummy_thrust()
	a.telegraph.strength = 0.4
	var first: float = a.first_active_time()
	assert_almost(TelegraphGuard.target_weight(a, 0.0, 0.1, 0.2), 1.0)
	assert_almost(TelegraphGuard.target_weight(a, first, 0.1, 0.2), 0.6, 0.001)
	assert_almost(TelegraphGuard.target_weight(a, first - 0.05, 0.1, 0.2), 0.8, 0.001)
	var last: float = TelegraphGuard.last_active_end(a)
	assert_almost(TelegraphGuard.target_weight(a, last, 0.1, 0.2), 0.6, 0.001)
	a.telegraph.strength = 1.0
	assert_almost(TelegraphGuard.target_weight(a, first, 0.1, 0.2), 0.0)
