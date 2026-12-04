extends TestCase


func test_parallel_segments() -> void:
	var d2: float = CombatGeometry.segment_distance_squared(Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0))
	assert_almost(d2, 1.0)


func test_crossing_segments() -> void:
	var pts: PackedVector3Array = CombatGeometry.closest_points_on_segments(Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(0, -1, 0.5), Vector3(0, 1, 0.5))
	assert_vec_almost(pts[0], Vector3(0, 0, 0))
	assert_vec_almost(pts[1], Vector3(0, 0, 0.5))


func test_clamped_endpoints() -> void:
	var d2: float = CombatGeometry.segment_distance_squared(Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(2, 1, 0), Vector3(3, 1, 0))
	assert_almost(d2, 2.0)


func test_degenerate_segments() -> void:
	var d2: float = CombatGeometry.segment_distance_squared(Vector3(0, 0, 0), Vector3(0, 0, 0), Vector3(0, 3, 4), Vector3(0, 3, 4))
	assert_almost(d2, 25.0)
	var d3: float = CombatGeometry.segment_distance_squared(Vector3(0, 0, 0), Vector3(0, 0, 0), Vector3(-1, 1, 0), Vector3(1, 1, 0))
	assert_almost(d3, 1.0)


func test_capsule_overlap() -> void:
	assert_true(CombatGeometry.capsules_overlap(Vector3(-1, 0, 0), Vector3(1, 0, 0), 0.3, Vector3(0, -1, 0.5), Vector3(0, 1, 0.5), 0.3))
	assert_false(CombatGeometry.capsules_overlap(Vector3(-1, 0, 0), Vector3(1, 0, 0), 0.3, Vector3(0, -1, 0.7), Vector3(0, 1, 0.7), 0.3))


func test_closest_point_on_segment() -> void:
	assert_vec_almost(CombatGeometry.closest_point_on_segment(Vector3(0.5, 2, 0), Vector3(0, 0, 0), Vector3(1, 0, 0)), Vector3(0.5, 0, 0))
	assert_vec_almost(CombatGeometry.closest_point_on_segment(Vector3(5, 0, 0), Vector3(0, 0, 0), Vector3(1, 0, 0)), Vector3(1, 0, 0))
