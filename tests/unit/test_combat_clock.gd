extends TestCase

const TICK: float = 1.0 / 60.0


func test_advances_normally() -> void:
	var c: CombatClock = CombatClock.new()
	assert_almost(c.advance(TICK), TICK)
	assert_almost(c.local_time, TICK)


func test_freeze_lasts_exact_real_time() -> void:
	var c: CombatClock = CombatClock.new()
	c.freeze(0.05)
	var total: float = 0.0
	for i: int in 3:
		total += c.advance(TICK)
	assert_almost(total, 0.0, 0.000001, "three frozen ticks at 60 Hz cover 50 ms")
	assert_false(c.is_frozen())
	assert_almost(c.advance(TICK), TICK)


func test_partial_freeze_consumes_part_of_a_tick() -> void:
	var c: CombatClock = CombatClock.new()
	c.freeze(0.01)
	assert_almost(c.advance(TICK), TICK - 0.01, 0.000001)


func test_overlapping_freezes_take_the_longer() -> void:
	var c: CombatClock = CombatClock.new()
	c.freeze(0.1)
	c.freeze(0.05)
	assert_almost(c.freeze_remaining(), 0.1)


func test_slow_motion_scales_and_expires() -> void:
	var c: CombatClock = CombatClock.new()
	c.slow(0.5, 0.25)
	var total: float = 0.0
	for i: int in 15:
		total += c.advance(TICK)
	assert_almost(total, 0.125, 0.0001, "0.25 s of real time at half speed")
	assert_false(c.is_slowed())
	assert_almost(c.advance(TICK), TICK)


func test_freeze_then_slow_in_one_tick() -> void:
	var c: CombatClock = CombatClock.new()
	c.freeze(0.005)
	c.slow(0.5, 1.0)
	assert_almost(c.advance(TICK), (TICK - 0.005) * 0.5, 0.000001)


func test_base_scale() -> void:
	var c: CombatClock = CombatClock.new()
	c.base_scale = 0.05
	assert_almost(c.advance(1.0), 0.05)


func test_lock_scale_multiplies_base_scale() -> void:
	var c: CombatClock = CombatClock.new()
	c.base_scale = 2.0
	c.lock_scale = 0.05
	assert_almost(c.advance(1.0), 0.1)
	assert_almost(c.current_scale(), 0.1)
	c.lock_scale = 1.0
	assert_almost(c.current_scale(), 2.0, 0.000001, "base_scale is untouched by the lock")
