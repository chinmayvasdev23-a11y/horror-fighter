extends TestCase

# Square wave between `low` and `high`, `flashes_per_second` flashes a second,
# sampled at 60 Hz for `seconds`; returns the most whole flashes seen in any
# one-second window.
func _worst(low: float, high: float, flashes_per_second: float, seconds: float) -> int:
	var monitor: FlashMonitor = FlashMonitor.new()
	var half: float = 0.5 / flashes_per_second
	var worst: int = 0
	var frames: int = int(seconds * 60.0)
	for i: int in frames:
		var t: float = float(i) / 60.0
		var phase: int = int(floor(t / half)) % 2
		monitor.add_sample(t, high if phase == 1 else low)
		worst = maxi(worst, monitor.flashes_in_window(t))
	return worst


func test_steady_light_has_no_flashes() -> void:
	var monitor: FlashMonitor = FlashMonitor.new()
	for i: int in 120:
		monitor.add_sample(float(i) / 60.0, 0.3)
	assert_eq(monitor.flashes_in_window(2.0), 0)
	assert_false(monitor.exceeds(2.0))


func test_one_pulse_is_one_flash() -> void:
	var monitor: FlashMonitor = FlashMonitor.new()
	monitor.add_sample(0.0, 0.1)
	monitor.add_sample(0.1, 0.6)
	monitor.add_sample(0.2, 0.1)
	monitor.add_sample(0.3, 0.1)
	assert_eq(monitor.flashes_in_window(0.3), 1)


func test_three_flashes_a_second_is_allowed_four_is_not() -> void:
	assert_true(_worst(0.1, 0.6, 3.0, 4.0) <= 3, "3 flashes a second is the limit")
	assert_true(_worst(0.1, 0.6, 4.0, 4.0) > 3, "4 flashes a second exceeds it")


func test_small_changes_do_not_count() -> void:
	assert_eq(_worst(0.30, 0.35, 5.0, 3.0), 0, "a 0.05 change is under 0.10")


func test_bright_images_do_not_count() -> void:
	# Both ends at or above 0.80: the darker image is not below 0.80.
	assert_eq(_worst(0.82, 0.98, 5.0, 3.0), 0)


func test_slow_fade_with_a_flicker_is_counted() -> void:
	var monitor: FlashMonitor = FlashMonitor.new()
	# A slow rise of 0.4 over a second, sampled at 60 Hz, is one transition.
	for i: int in 61:
		monitor.add_sample(float(i) / 60.0, 0.1 + 0.4 * float(i) / 60.0)
	assert_eq(monitor.transitions_in_window(1.0), 1)
	assert_eq(monitor.flashes_in_window(1.0), 0)


func test_old_flashes_leave_the_window() -> void:
	var monitor: FlashMonitor = FlashMonitor.new()
	for i: int in 4:
		monitor.add_sample(float(i) * 0.1, 0.1 if i % 2 == 0 else 0.6)
	assert_gt(float(monitor.transitions_in_window(0.4)), 0.0)
	monitor.add_sample(5.0, 0.6)
	assert_eq(monitor.transitions_in_window(5.0), 0, "a long calm clears the count")


func test_small_wobble_does_not_turn_a_run() -> void:
	var monitor: FlashMonitor = FlashMonitor.new()
	var value: float = 0.1
	for i: int in 30:
		value += 0.01
		# Wobble of 0.002 on top of a steady rise.
		monitor.add_sample(float(i) / 60.0, value + (0.002 if i % 2 == 0 else 0.0))
	assert_eq(monitor.transitions_in_window(0.5), 1)


func test_reset() -> void:
	var monitor: FlashMonitor = FlashMonitor.new()
	for i: int in 20:
		monitor.add_sample(float(i) * 0.05, 0.1 if i % 2 == 0 else 0.7)
	assert_true(monitor.exceeds(1.0, 1))
	monitor.reset()
	assert_eq(monitor.transitions_in_window(1.0), 0)
