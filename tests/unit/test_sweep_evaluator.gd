extends TestCase


static func arc() -> SweptVolume:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.ARC
	s.start_angle_deg = -90.0
	s.end_angle_deg = 90.0
	s.inner_radius = 0.5
	s.outer_radius = 2.0
	s.height = 1.0
	s.end_height = 1.0
	return s


func test_arc_goes_right_to_left() -> void:
	var s: SweptVolume = arc()
	var start: PackedVector3Array = SweepEvaluator.local_capsule(s, 0.0)
	assert_vec_almost(start[0], Vector3(0.5, 1.0, 0.0))
	assert_vec_almost(start[1], Vector3(2.0, 1.0, 0.0))
	var middle: PackedVector3Array = SweepEvaluator.local_capsule(s, 0.5)
	assert_vec_almost(middle[1], Vector3(0.0, 1.0, -2.0), 0.0001, "angle 0 points forward (-Z)")
	var finish: PackedVector3Array = SweepEvaluator.local_capsule(s, 1.0)
	assert_vec_almost(finish[1], Vector3(-2.0, 1.0, 0.0))


func test_thrust_trails_tip() -> void:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.THRUST
	s.start_offset = Vector3(0, 1, -0.5)
	s.end_offset = Vector3(0, 1, -2.5)
	s.blade_length = 1.0
	var c: PackedVector3Array = SweepEvaluator.local_capsule(s, 1.0)
	assert_vec_almost(c[1], Vector3(0, 1, -2.5))
	assert_vec_almost(c[0], Vector3(0, 1, -1.5))


func test_slam_from_overhead_to_level() -> void:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.SLAM
	s.start_angle_deg = 90.0
	s.end_angle_deg = 0.0
	s.height = 1.5
	s.inner_radius = 0.5
	s.outer_radius = 2.0
	var up: PackedVector3Array = SweepEvaluator.local_capsule(s, 0.0)
	assert_vec_almost(up[1], Vector3(0, 3.5, 0))
	var level: PackedVector3Array = SweepEvaluator.local_capsule(s, 1.0)
	assert_vec_almost(level[0], Vector3(0, 1.5, -0.5))
	assert_vec_almost(level[1], Vector3(0, 1.5, -2.0))


func test_world_transform() -> void:
	var s: SweptVolume = arc()
	var xform: Transform3D = Transform3D(Basis(Vector3.UP, PI), Vector3(10, 0, 0))
	var c: PackedVector3Array = SweepEvaluator.world_capsule(s, 0.5, xform)
	assert_vec_almost(c[1], Vector3(10, 1, 2), 0.0001, "turned around, forward is +Z")


func test_easing() -> void:
	var s: SweptVolume = arc()
	s.ease_curve = 2.0
	assert_almost(SweepEvaluator.eased(s, 0.5), 0.25)
	s.ease_curve = 1.0
	assert_almost(SweepEvaluator.eased(s, 0.5), 0.5)


func test_shockwave_radius() -> void:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.SHOCKWAVE
	s.inner_radius = 0.5
	s.outer_radius = 5.0
	assert_almost(SweepEvaluator.shockwave_radius(s, 0.5), 2.75)
