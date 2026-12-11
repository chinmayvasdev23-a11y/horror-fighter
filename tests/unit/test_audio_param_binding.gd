extends TestCase
# AudioParamBinding: parameter value -> curve -> output, and its validation.


func _binding(target: AudioParamBinding.Target, out_min: float, out_max: float) -> AudioParamBinding:
	var b: AudioParamBinding = AudioParamBinding.new()
	b.param = &"tension"
	b.target = target
	b.in_min = 0.0
	b.in_max = 1.0
	b.out_min = out_min
	b.out_max = out_max
	return b


func test_linear_mapping_and_clamping() -> void:
	var b: AudioParamBinding = _binding(AudioParamBinding.Target.VOLUME_DB, -12.0, 0.0)
	assert_almost(b.evaluate(0.0), -12.0)
	assert_almost(b.evaluate(0.5), -6.0)
	assert_almost(b.evaluate(1.0), 0.0)
	assert_almost(b.evaluate(-3.0), -12.0, 0.0001, "below the input range holds the low end")
	assert_almost(b.evaluate(9.0), 0.0, 0.0001, "above the input range holds the high end")


func test_input_range_can_run_backwards_in_output() -> void:
	var b: AudioParamBinding = _binding(AudioParamBinding.Target.VOLUME_DB, 0.0, -24.0)
	b.in_min = 10.0
	b.in_max = 20.0
	assert_almost(b.evaluate(15.0), -12.0)


func test_curve_shapes_the_response() -> void:
	var b: AudioParamBinding = _binding(AudioParamBinding.Target.PITCH, 1.0, 2.0)
	# A curve that stays low until late: 0 at 0, 0.1 at 0.5, 1 at 1.
	var curve: Curve = Curve.new()
	curve.add_point(Vector2(0.0, 0.0), 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	curve.add_point(Vector2(0.5, 0.1), 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	curve.add_point(Vector2(1.0, 1.0), 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	b.curve = curve
	assert_almost(b.evaluate(0.5), 1.1, 0.02)
	assert_almost(b.evaluate(1.0), 2.0, 0.001)
	assert_lt(b.evaluate(0.5), 1.5, "the curve is below the straight line at the middle")


func test_lowpass_interpolates_on_a_log_scale() -> void:
	var b: AudioParamBinding = _binding(AudioParamBinding.Target.LOWPASS_HZ, 500.0, 20000.0)
	assert_almost(b.evaluate(0.0), 500.0, 0.01)
	assert_almost(b.evaluate(1.0), 20000.0, 0.5)
	# Halfway on a log scale is the geometric mean, not the arithmetic one.
	assert_almost(b.evaluate(0.5), sqrt(500.0 * 20000.0), 0.5)


func test_neutral_values() -> void:
	assert_almost(_binding(AudioParamBinding.Target.VOLUME_DB, -6.0, 0.0).neutral(), 0.0)
	assert_almost(_binding(AudioParamBinding.Target.PITCH, 0.5, 2.0).neutral(), 1.0)
	assert_almost(_binding(AudioParamBinding.Target.LOWPASS_HZ, 500.0, 5000.0).neutral(), AudioBusSetup.LOWPASS_OPEN_HZ)


func test_validation() -> void:
	assert_empty(_binding(AudioParamBinding.Target.VOLUME_DB, -6.0, 0.0).validate())
	var unnamed: AudioParamBinding = _binding(AudioParamBinding.Target.VOLUME_DB, -6.0, 0.0)
	unnamed.param = &""
	assert_not_empty(unnamed.validate())
	var flat: AudioParamBinding = _binding(AudioParamBinding.Target.VOLUME_DB, -6.0, 0.0)
	flat.in_max = flat.in_min
	assert_not_empty(flat.validate())
	assert_not_empty(_binding(AudioParamBinding.Target.PITCH, 0.0, 1.0).validate(), "pitch of 0 is refused")
	assert_not_empty(_binding(AudioParamBinding.Target.LOWPASS_HZ, 5.0, 5000.0).validate(), "cutoff under 20 Hz is refused")
	assert_not_empty(_binding(AudioParamBinding.Target.LOWPASS_HZ, 500.0, 30000.0).validate(), "cutoff above the open value is refused")
