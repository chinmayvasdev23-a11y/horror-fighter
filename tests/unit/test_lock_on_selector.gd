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


func part(actor: StringName, p: Vector3, priority: int = 0, seen: bool = true) -> Dictionary:
	return {"actor": actor, "position": p, "weight": 1.0, "lower_limb": false, "priority": priority, "visible": seen}


func test_priority_picks_the_part_on_the_best_actor() -> void:
	# The torso scores best, but the head has priority on the same boss.
	var c: Array[Dictionary] = [part(&"colossus", Vector3(0, 3, -8)), part(&"colossus", Vector3(0, 12, -10), 2), part(&"other", Vector3(5, 1, -20), 5)]
	assert_eq(LockOnSelector.pick(Vector3.ZERO, Vector3.FORWARD, c, Vector3.ZERO), 1)


func test_priority_never_jumps_to_another_actor_or_an_unseen_part() -> void:
	var c: Array[Dictionary] = [part(&"near", Vector3(0, 1, -5)), part(&"far", Vector3(1, 1, -15), 9), part(&"near", Vector3(0, 6, -5), 3, false)]
	assert_eq(LockOnSelector.pick(Vector3.ZERO, Vector3.FORWARD, c, Vector3.ZERO), 0)


func test_equal_priority_keeps_the_best_score() -> void:
	var c: Array[Dictionary] = [part(&"giant", Vector3(3, 6, -9), 1), part(&"giant", Vector3(0, 2, -5), 1)]
	assert_eq(LockOnSelector.pick(Vector3.ZERO, Vector3.FORWARD, c, Vector3.ZERO), 1)


func test_retarget_moves_to_the_same_actor() -> void:
	var c: Array[Dictionary] = [part(&"other", Vector3(0, 10, -1)), part(&"colossus", Vector3(0, 2, -6)), part(&"colossus", Vector3(0, 9, -6))]
	assert_eq(LockOnSelector.retarget(c, &"colossus", Vector3(0, 10, -6)), 2, "nearest to the lost point")
	c[1]["priority"] = 1
	assert_eq(LockOnSelector.retarget(c, &"colossus", Vector3(0, 10, -6)), 1, "priority first")
	assert_eq(LockOnSelector.retarget(c, &"gone", Vector3.ZERO), -1, "nothing left on that actor")
