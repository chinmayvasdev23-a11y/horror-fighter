extends TestCase


func test_first_flash_is_granted_up_to_the_cap() -> void:
	var limiter: FlashLimiter = FlashLimiter.new()
	assert_almost(limiter.request(0.0, 0.4), 0.4)
	assert_almost(limiter.request(1.5, 1.0), 0.6, 0.0001, "capped at the normal luminance cap")


func test_rate_cap_normal_allows_three_per_second() -> void:
	var limiter: FlashLimiter = FlashLimiter.new()
	assert_gt(limiter.request(0.0, 0.3), 0.0)
	assert_gt(limiter.request(0.3, 0.3), 0.0)
	assert_gt(limiter.request(0.6, 0.3), 0.0)
	assert_almost(limiter.request(0.9, 0.3), 0.0, 0.0001, "fourth in a second is refused")
	assert_gt(limiter.request(1.05, 0.3), 0.0, "the first one has left the window")


func test_refused_flash_does_not_use_up_the_window() -> void:
	var limiter: FlashLimiter = FlashLimiter.new()
	limiter.set_level(FlashLimiter.Level.PHOTOSENSITIVE)
	assert_gt(limiter.request(0.0, 0.1, Color.WHITE), 0.0)
	assert_almost(limiter.request(0.4, 0.1, Color.WHITE), 0.0)
	assert_almost(limiter.request(0.8, 0.1, Color.WHITE), 0.0)
	assert_gt(limiter.request(1.01, 0.1, Color.WHITE), 0.0, "refusals never extend the wait")


func test_levels_get_stricter() -> void:
	var normal: FlashLimiter = FlashLimiter.new()
	var reduced: FlashLimiter = FlashLimiter.new()
	var photo: FlashLimiter = FlashLimiter.new()
	reduced.set_level(FlashLimiter.Level.REDUCED)
	photo.set_level(FlashLimiter.Level.PHOTOSENSITIVE)
	assert_gt(normal.per_second(), reduced.per_second())
	assert_gt(reduced.per_second(), photo.per_second())
	assert_gt(normal.max_delta(Color.WHITE), reduced.max_delta(Color.WHITE))
	assert_gt(reduced.max_delta(Color.WHITE), photo.max_delta(Color.WHITE))
	assert_almost(photo.request(0.0, 1.0), 0.1)


func test_every_level_stays_inside_the_w3c_rate() -> void:
	for level: int in [FlashLimiter.Level.NORMAL, FlashLimiter.Level.REDUCED, FlashLimiter.Level.PHOTOSENSITIVE]:
		var limiter: FlashLimiter = FlashLimiter.new()
		limiter.set_level(level as FlashLimiter.Level)
		var granted: int = 0
		for i: int in 600:
			if limiter.request(float(i) / 60.0, 1.0) > 0.0:
				granted += 1
		# Ten seconds of constant requests: never more than 3 per second.
		assert_true(granted <= 30, "level %d granted %d" % [level, granted])
		assert_gt(float(granted), 0.0)


func test_saturated_red_is_cut_harder() -> void:
	var limiter: FlashLimiter = FlashLimiter.new()
	assert_true(FlashLimiter.is_saturated_red(Color(0.9, 0.05, 0.05)))
	assert_false(FlashLimiter.is_saturated_red(Color.WHITE))
	assert_false(FlashLimiter.is_saturated_red(Color(0.7, 0.5, 0.4)))
	assert_false(FlashLimiter.is_saturated_red(Color.BLACK))
	assert_almost(limiter.request(0.0, 1.0, Color(0.9, 0.05, 0.05)), 0.3)


func test_photosensitivity_blocks_red_flashes() -> void:
	var limiter: FlashLimiter = FlashLimiter.new()
	limiter.set_level(FlashLimiter.Level.PHOTOSENSITIVE)
	assert_almost(limiter.request(0.0, 1.0, Color(1.0, 0.0, 0.0)), 0.0)
	assert_eq(limiter.flashes_in_window(0.0), 0, "a blocked red flash is not counted")
	assert_gt(limiter.request(0.0, 1.0, Color.WHITE), 0.0)


func test_small_flashes_are_not_counted() -> void:
	var limiter: FlashLimiter = FlashLimiter.new()
	for i: int in 10:
		assert_gt(limiter.request(0.0, 0.2, Color.WHITE, 0.005), 0.0)
	assert_eq(limiter.flashes_in_window(0.0), 0)
	assert_almost(limiter.request(0.0, 1.0, Color.WHITE, 0.005), 0.6, 0.0001, "still luminance-capped")


func test_zero_or_negative_request_is_nothing() -> void:
	var limiter: FlashLimiter = FlashLimiter.new()
	assert_almost(limiter.request(0.0, 0.0), 0.0)
	assert_almost(limiter.request(0.0, -1.0), 0.0)
	assert_eq(limiter.flashes_in_window(0.0), 0)


func test_next_allowed_time() -> void:
	var limiter: FlashLimiter = FlashLimiter.new()
	limiter.set_level(FlashLimiter.Level.REDUCED)
	assert_almost(limiter.next_allowed_time(0.0), 0.0)
	limiter.request(0.0, 0.2)
	limiter.request(0.25, 0.2)
	assert_almost(limiter.next_allowed_time(0.5), 1.0, 0.0001, "waits for the oldest to leave")
	assert_almost(limiter.request(0.5, 0.2), 0.0)
	assert_gt(limiter.request(1.0, 0.2), 0.0)


func test_level_from_settings() -> void:
	var settings: GameSettings = GameSettings.new()
	var limiter: FlashLimiter = FlashLimiter.new()
	limiter.apply_settings(settings)
	assert_eq(limiter.level, FlashLimiter.Level.NORMAL, "defaults are normal")
	settings.set_value("comfort/flash_reduction", true)
	limiter.apply_settings(settings)
	assert_eq(limiter.level, FlashLimiter.Level.REDUCED)
	settings.set_value("comfort/photosensitivity_mode", true)
	limiter.apply_settings(settings)
	assert_eq(limiter.level, FlashLimiter.Level.PHOTOSENSITIVE, "photosensitivity wins")
	assert_eq(FlashLimiter.level_from_flags(false, true), FlashLimiter.Level.PHOTOSENSITIVE)


func test_relative_luminance() -> void:
	assert_almost(FlashLimiter.relative_luminance(Color.BLACK), 0.0)
	assert_almost(FlashLimiter.relative_luminance(Color.WHITE), 1.0, 0.001)
	assert_gt(FlashLimiter.relative_luminance(Color(0.0, 1.0, 0.0)), FlashLimiter.relative_luminance(Color(1.0, 0.0, 0.0)))


func test_reset_clears_the_window() -> void:
	var limiter: FlashLimiter = FlashLimiter.new()
	limiter.set_level(FlashLimiter.Level.PHOTOSENSITIVE)
	limiter.request(0.0, 0.1)
	limiter.reset()
	assert_gt(limiter.request(0.1, 0.1), 0.0)


func test_limiter_output_passes_the_monitor() -> void:
	# Feed the limiter's granted flashes (a 0.15 s pulse each) into the monitor
	# at 60 Hz for ten seconds of constant requests. No level may break the
	# three-flashes-per-second rule, at any moment.
	for level: int in [FlashLimiter.Level.NORMAL, FlashLimiter.Level.REDUCED, FlashLimiter.Level.PHOTOSENSITIVE]:
		var limiter: FlashLimiter = FlashLimiter.new()
		limiter.set_level(level as FlashLimiter.Level)
		var monitor: FlashMonitor = FlashMonitor.new()
		var pulse_end: float = -1.0
		var pulse_level: float = 0.0
		var worst: int = 0
		var allowed: int = limiter.per_second()
		for i: int in 601:
			var t: float = float(i) / 60.0
			if t >= pulse_end:
				pulse_level = 0.0
				var grant: float = limiter.request(t, 1.0)
				if grant > 0.0:
					pulse_level = grant
					pulse_end = t + 0.15
			monitor.add_sample(t, 0.05 + pulse_level)
			worst = maxi(worst, monitor.flashes_in_window(t))
		assert_true(worst <= allowed, "level %d: %d flashes in a second, allowed %d" % [level, worst, allowed])
		assert_gt(float(worst), 0.0, "the monitor saw the flashes")
