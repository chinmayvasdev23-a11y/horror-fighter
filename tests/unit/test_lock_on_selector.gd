extends TestCase


func candidate(p: Vector3, weight: float = 1.0, lower: bool = false, seen: bool = true) -> Dictionary:
	return {"position": p, "weight": weight, "lower_limb": lower, "visible": seen}


func test_prefers_centre_and_near() -> void:
	var c: Array[Dictionary] = [candidate(Vector3(6, 1, -6)), candidate(Vector3(0, 1, -5)), candidate(Vector3(0, 1, -25))]
	assert_eq(LockOnSelector.pick(Vector3.ZERO, Vector3.FORWARD, c, Vector3.ZERO), 1)


func test_ignores_hidden_far_and_behind() -> void:
	var c: Array[Dictionary] = [candidate(Vector3(0, 1, -5), 1.0, false, false), candidate(Vector3(0, 1, 5)), candidate(Vector3(0, 1, -50))]
	assert_eq(LockOnSelector.pick(Vector3.ZERO, Vector3.FORWARD, c, Vector3.ZERO), -1)


func test_lower_limb_bonus_up_close() -> void:
	var c: Array[Dictionary] = [candidate(Vector3(0, 6, -4)), candidate(Vector3(0.8, 0.5, -3), 1.0, true)]
	assert_eq(LockOnSelector.pick(Vector3(0, 1.5, 0), Vector3.FORWARD, c, Vector3.ZERO), 1)


func test_weight_scales_score() -> void:
	var c: Array[Dictionary] = [candidate(Vector3(0, 1, -5), 0.2), candidate(Vector3(1, 1, -6), 1.0)]
	assert_eq(LockOnSelector.pick(Vector3.ZERO, Vector3.FORWARD, c, Vector3.ZERO), 1)


func test_cycle_left_and_right() -> void:
	var c: Array[Dictionary] = [candidate(Vector3(0, 1, -5)), candidate(Vector3(-3, 1, -5)), candidate(Vector3(3, 1, -5))]
	assert_eq(LockOnSelector.cycle(Vector3.ZERO, Vector3.RIGHT, c, 0, 1), 2)
	assert_eq(LockOnSelector.cycle(Vector3.ZERO, Vector3.RIGHT, c, 0, -1), 1)
	assert_eq(LockOnSelector.cycle(Vector3.ZERO, Vector3.RIGHT, c, 2, 1), 1, "wraps around")
