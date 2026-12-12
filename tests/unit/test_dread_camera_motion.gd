extends TestCase
# S4.F2: the FOV breath and roll drift that follow the Dread Director's camera
# channels (DreadCameraMotion).

const DT: float = 1.0 / 60.0


# Largest swing each way over a long stretch: [fov degrees, roll degrees].
func _peaks(motion: DreadCameraMotion, breathing: float, drift: float) -> Array[float]:
	var fov: float = 0.0
	var roll: float = 0.0
	for i: int in 60 * 24:
		motion.step(DT, breathing, drift)
		fov = maxf(fov, absf(motion.fov_deg))
		roll = maxf(roll, absf(rad_to_deg(motion.roll)))
	var out: Array[float] = [fov, roll]
	return out


func test_still_at_zero() -> void:
	var peaks: Array[float] = _peaks(DreadCameraMotion.new(), 0.0, 0.0)
	assert_eq(peaks[0], 0.0)
	assert_eq(peaks[1], 0.0)


func test_swing_grows_with_the_channels() -> void:
	var low: Array[float] = _peaks(DreadCameraMotion.new(), 0.2, 0.2)
	var high: Array[float] = _peaks(DreadCameraMotion.new(), 1.0, 1.0)
	assert_gt(low[0], 0.0)
	assert_gt(high[0], low[0] * 4.0)
	assert_gt(high[1], low[1] * 4.0)
	assert_between(high[0], DreadCameraMotion.BREATH_FOV_DEG * 0.99, DreadCameraMotion.BREATH_FOV_DEG + 0.001)
	assert_between(high[1], DreadCameraMotion.ROLL_DEG * 0.99, DreadCameraMotion.ROLL_DEG + 0.001)


func test_channels_are_clamped() -> void:
	var peaks: Array[float] = _peaks(DreadCameraMotion.new(), 5.0, -2.0)
	assert_lt(peaks[0], DreadCameraMotion.BREATH_FOV_DEG + 0.001)
	assert_eq(peaks[1], 0.0)


func test_a_channel_switched_off_is_followed_not_jumped() -> void:
	var motion: DreadCameraMotion = DreadCameraMotion.new()
	for i: int in 120:
		motion.step(DT, 1.0, 1.0)
	assert_almost(motion.breathing, 1.0)
	motion.step(DT, 0.0, 0.0)
	assert_almost(motion.breathing, 1.0 - DreadCameraMotion.LEVEL_RATE * DT)
	for i: int in 60:
		motion.step(DT, 0.0, 0.0)
	assert_eq(motion.fov_deg, 0.0)
	assert_eq(motion.roll, 0.0)


func test_no_time_no_change() -> void:
	var motion: DreadCameraMotion = DreadCameraMotion.new()
	motion.step(0.0, 1.0, 1.0)
	assert_eq(motion.breathing, 0.0)
