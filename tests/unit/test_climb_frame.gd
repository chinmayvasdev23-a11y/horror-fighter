extends TestCase

# ClimbFrame (S3.14): the climb camera's smoothed reference frame.

const DT: float = 1.0 / 60.0


func test_first_step_adopts_the_zone() -> void:
	var f: ClimbFrame = ClimbFrame.new()
	assert_false(f.is_active())
	var wall: Basis = ClimbFrame.tilt_basis(Vector3(0, 0, 1))
	var got: Basis = f.step(wall, DT)
	assert_true(f.is_active())
	assert_almost(ClimbFrame.angle_between_deg(got, wall), 0.0, 0.1)


func test_hard_swing_is_spread_over_frames() -> void:
	var f: ClimbFrame = ClimbFrame.new()
	f.reset(Basis.IDENTITY)
	var swung: Basis = Basis(Vector3.RIGHT, deg_to_rad(90.0))
	var first: Basis = f.step(swung, DT)
	var turned: float = ClimbFrame.angle_between_deg(first, Basis.IDENTITY)
	assert_gt(turned, 0.0, "it starts to follow")
	assert_lt(turned, f.max_turn_deg_per_s * DT + 0.01, "no faster than the turn limit")
	for i: int in 179:
		f.step(swung, DT)
	assert_lt(ClimbFrame.angle_between_deg(f.basis(), swung), 1.0, "caught up after 3 s")


func test_slow_motion_is_followed_closely() -> void:
	var f: ClimbFrame = ClimbFrame.new()
	f.reset(Basis.IDENTITY)
	var worst: float = 0.0
	# The body leans 20 degrees per second for 3 seconds.
	for i: int in 180:
		var zone: Basis = Basis(Vector3.FORWARD, deg_to_rad(20.0 * float(i + 1) * DT))
		f.step(zone, DT)
		worst = maxf(worst, ClimbFrame.angle_between_deg(f.basis(), zone))
	assert_lt(worst, 10.0, "lags a few degrees at most")
	assert_gt(worst, 0.5, "but does lag: it is smoothed")


func test_zero_delta_keeps_the_frame() -> void:
	var f: ClimbFrame = ClimbFrame.new()
	f.reset(Basis.IDENTITY)
	var got: Basis = f.step(Basis(Vector3.RIGHT, 1.0), 0.0)
	assert_almost(ClimbFrame.angle_between_deg(got, Basis.IDENTITY), 0.0)


func test_tilt_basis_maps_up_to_the_surface_up() -> void:
	for up: Vector3 in [Vector3.UP, Vector3(0, 0, 1), Vector3(1, 1, 0).normalized(), Vector3.DOWN, Vector3(0.001, -1, 0).normalized()]:
		var b: Basis = ClimbFrame.tilt_basis(up)
		assert_vec_almost(b * Vector3.UP, up, 0.0001, "up %s" % str(up))
		assert_almost(b.determinant(), 1.0, 0.0001, "a pure rotation")
	assert_vec_almost(ClimbFrame.tilt_basis(Vector3(0, 0, 1)) * Vector3.RIGHT, Vector3.RIGHT, 0.0001, "keeps heading: no spin about the vertical")


func test_clear_resets() -> void:
	var f: ClimbFrame = ClimbFrame.new()
	f.reset(Basis(Vector3.RIGHT, 1.0))
	f.clear()
	assert_false(f.is_active())
	assert_almost(ClimbFrame.angle_between_deg(f.basis(), Basis.IDENTITY), 0.0)
