extends TestCase


func test_trauma_decays_linearly() -> void:
	var s: CameraShake = CameraShake.new()
	s.add(1.0)
	s.tick(0.5)
	assert_almost(s.trauma, 0.55)
	s.tick(1.0)
	assert_almost(s.trauma, 0.0)


func test_offsets_bounded_and_squared() -> void:
	var s: CameraShake = CameraShake.new()
	s.add(0.5)
	assert_almost(s.intensity(), 0.25)
	for i: int in 60:
		var o: Vector3 = s.tick(1.0 / 60.0)
		assert_true(absf(o.x) <= deg_to_rad(3.0) + 0.0001 and absf(o.z) <= deg_to_rad(2.0) + 0.0001)


func test_comfort_scale_zero_disables() -> void:
	var s: CameraShake = CameraShake.new()
	s.comfort_scale = 0.0
	s.add(1.0)
	assert_eq(s.tick(0.016), Vector3.ZERO)


func test_trauma_is_capped() -> void:
	var s: CameraShake = CameraShake.new()
	s.add(0.8)
	s.add(0.8)
	assert_almost(s.trauma, 1.0)
