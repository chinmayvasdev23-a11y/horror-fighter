extends TestCase
# The synthesised placeholder sounds as pure logic (S4.3): no scene tree, no
# audio device. Checks level and range, silence at gain 0, determinism, and the
# property each sound is made for.

const RATE: float = 22050.0


func _render(src: SynthSource, seconds: float, chunk: int = 441) -> PackedVector2Array:
	var total: int = int(seconds * RATE)
	var out: PackedVector2Array = PackedVector2Array()
	var done: int = 0
	while done < total:
		var n: int = mini(chunk, total - done)
		out.append_array(src.render(n))
		done += n
	return out


func _rms(frames: PackedVector2Array, channel: int = -1) -> float:
	if frames.is_empty():
		return 0.0
	var sum: float = 0.0
	for f: Vector2 in frames:
		if channel == 0:
			sum += f.x * f.x
		elif channel == 1:
			sum += f.y * f.y
		else:
			sum += 0.5 * (f.x * f.x + f.y * f.y)
	return sqrt(sum / float(frames.size()))


func _peak(frames: PackedVector2Array) -> float:
	var peak: float = 0.0
	for f: Vector2 in frames:
		peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
	return peak


# Power of the left channel at one frequency (Goertzel).
func _power_at(frames: PackedVector2Array, hz: float) -> float:
	var w: float = TAU * hz / RATE
	var coeff: float = 2.0 * cos(w)
	var s1: float = 0.0
	var s2: float = 0.0
	for f: Vector2 in frames:
		var s: float = f.x + coeff * s1 - s2
		s2 = s1
		s1 = s
	return (s1 * s1 + s2 * s2 - coeff * s1 * s2) / float(frames.size())


func _all_finite(frames: PackedVector2Array) -> bool:
	for f: Vector2 in frames:
		if not (is_finite(f.x) and is_finite(f.y)):
			return false
	return true


func _loud(src: SynthSource) -> void:
	src.set_param(&"gain", 1.0)


func _sources() -> Array[SynthSource]:
	var list: Array[SynthSource] = [
		HeartbeatSynth.new(RATE, 3),
		DroneSynth.new(RATE, 3),
		RiserSynth.new(RATE, 3),
		WindSynth.new(RATE, 3),
		WhisperSynth.new(RATE, 3),
	]
	return list


# Every source

func test_a_source_is_silent_until_its_gain_is_raised() -> void:
	for src: SynthSource in _sources():
		assert_true(src.is_silent())
		var frames: PackedVector2Array = _render(src, 0.2)
		assert_eq(frames.size(), int(0.2 * RATE))
		assert_eq(_peak(frames), 0.0, "silent at the default gain")


func test_a_source_makes_sound_in_range_at_full_gain() -> void:
	for src: SynthSource in _sources():
		_loud(src)
		if src is WhisperSynth:
			(src as WhisperSynth).set_param(&"density", 3.0)
		var frames: PackedVector2Array = _render(src, 3.0)
		assert_true(_all_finite(frames))
		assert_between(_peak(frames), 0.0, 1.0)
		assert_gt(_rms(frames), 0.01, "%s makes sound" % src.get_script().get_global_name())
		assert_false(src.is_silent())


func test_render_returns_exactly_the_frames_asked_for() -> void:
	for src: SynthSource in _sources():
		_loud(src)
		for n: int in [1, 7, 441, 2205]:
			assert_eq(src.render(n).size(), n)


func test_the_same_seed_gives_the_same_sound_and_another_seed_does_not() -> void:
	var a: WindSynth = WindSynth.new(RATE, 11)
	var b: WindSynth = WindSynth.new(RATE, 11)
	var c: WindSynth = WindSynth.new(RATE, 12)
	_loud(a)
	_loud(b)
	_loud(c)
	var fa: PackedVector2Array = _render(a, 0.5)
	var fb: PackedVector2Array = _render(b, 0.5)
	var fc: PackedVector2Array = _render(c, 0.5)
	assert_true(fa == fb, "same seed, same frames")
	assert_false(fa == fc, "other seed, other frames")


func test_the_output_does_not_depend_on_how_it_is_cut_into_blocks() -> void:
	# The player asks for different block sizes each frame.
	var a: DroneSynth = DroneSynth.new(RATE, 5)
	var b: DroneSynth = DroneSynth.new(RATE, 5)
	_loud(a)
	_loud(b)
	# Settle the gain ramp first, so both start at the same level.
	a.render(441)
	b.render(441)
	var whole: PackedVector2Array = a.render(4410)
	var parts: PackedVector2Array = PackedVector2Array()
	for n: int in [1000, 1, 2000, 1409]:
		parts.append_array(b.render(n))
	assert_eq(parts.size(), whole.size())
	var worst: float = 0.0
	for i: int in whole.size():
		worst = maxf(worst, absf(whole[i].x - parts[i].x))
	assert_between(worst, 0.0, 0.0001)


func test_a_gain_change_is_ramped_not_stepped() -> void:
	var src: DroneSynth = DroneSynth.new(RATE, 5)
	_loud(src)
	_render(src, 0.5)
	src.set_param(&"gain", 0.0)
	var frames: PackedVector2Array = src.render(441)
	# The last frames are quieter than the first.
	var first: float = 0.0
	var last: float = 0.0
	for i: int in 50:
		first = maxf(first, absf(frames[i].x))
		last = maxf(last, absf(frames[frames.size() - 1 - i].x))
	assert_gt(first, last * 3.0, "fades towards silence across the block")
	src.render(441)
	assert_true(src.is_silent(), "silent once the ramp is done")


func test_an_unknown_parameter_is_ignored() -> void:
	var src: HeartbeatSynth = HeartbeatSynth.new(RATE, 1)
	src.set_param(&"nonsense", 5.0)
	assert_eq(src.get_param(&"nonsense"), 0.0)


# Heartbeat

func _envelope_peaks(frames: PackedVector2Array, window: int, threshold: float) -> Array[float]:
	# Times (seconds) of the local maxima of the smoothed level.
	var env: PackedFloat32Array = PackedFloat32Array()
	var acc: float = 0.0
	var i: int = 0
	while i + window <= frames.size():
		acc = 0.0
		for j: int in window:
			acc += absf(frames[i + j].x)
		env.append(acc / float(window))
		i += window
	var times: Array[float] = []
	for k: int in range(1, env.size() - 1):
		if env[k] > threshold and env[k] >= env[k - 1] and env[k] > env[k + 1]:
			times.append(float(k * window + window / 2) / RATE)
	return times


func test_the_heartbeat_has_two_thumps_per_beat_at_the_set_rate() -> void:
	var src: HeartbeatSynth = HeartbeatSynth.new(RATE, 1)
	_loud(src)
	src.set_param(&"rate", 60.0)
	var frames: PackedVector2Array = _render(src, 5.0)
	assert_between(float(src.beats_started()), 5.0, 6.0, "five beats in five seconds at 60 bpm")
	var peaks: Array[float] = _envelope_peaks(frames, 1100, 0.05)
	# Two thumps per beat, so about ten peaks in five seconds.
	assert_between(float(peaks.size()), 9.0, 11.0, "peaks: %s" % str(peaks))
	# Thumps come in close pairs (lub-dub), pairs a beat apart.
	var gaps: Array[float] = []
	for k: int in range(1, peaks.size()):
		gaps.append(peaks[k] - peaks[k - 1])
	assert_between(gaps.min(), 0.15, 0.4, "lub to dub")
	assert_between(gaps.max(), 0.55, 0.85, "dub to the next lub")


func test_the_beat_rate_follows_the_parameter_from_the_next_beat() -> void:
	var src: HeartbeatSynth = HeartbeatSynth.new(RATE, 1)
	_loud(src)
	src.set_param(&"rate", 60.0)
	_render(src, 0.5)
	assert_eq(src.beats_started(), 1)
	src.set_param(&"rate", 120.0)
	# The beat under way keeps its one-second length.
	_render(src, 0.4)
	assert_eq(src.beats_started(), 1, "no new beat in the middle of one")
	_render(src, 0.2)
	assert_eq(src.beats_started(), 2)
	_render(src, 2.0)
	# After that the beats come every half second: 4 more in 2 s.
	assert_between(float(src.beats_started()), 5.0, 7.0)


func test_a_fast_heartbeat_squeezes_the_second_thump_closer() -> void:
	var slow: HeartbeatSynth = HeartbeatSynth.new(RATE, 1)
	var fast: HeartbeatSynth = HeartbeatSynth.new(RATE, 1)
	_loud(slow)
	_loud(fast)
	slow.set_param(&"rate", 50.0)
	fast.set_param(&"rate", 180.0)
	_render(slow, 0.1)
	_render(fast, 0.1)
	assert_gt(slow.dub_offset(), fast.dub_offset())
	assert_gt(fast.dub_offset(), 0.05)


func test_the_heartbeat_is_low() -> void:
	var src: HeartbeatSynth = HeartbeatSynth.new(RATE, 1)
	_loud(src)
	var frames: PackedVector2Array = _render(src, 2.0)
	assert_gt(_power_at(frames, 54.0), _power_at(frames, 1500.0) * 100.0)


# Drone

func test_the_drone_sits_on_its_fundamental_when_it_is_not_wandering() -> void:
	var src: DroneSynth = DroneSynth.new(RATE, 2)
	_loud(src)
	src.set_param(&"depth", 0.0)
	var frames: PackedVector2Array = _render(src, 2.0)
	assert_gt(_power_at(frames, 55.0), _power_at(frames, 90.0) * 20.0)


func test_the_drone_pitch_wanders_but_stays_inside_its_reach() -> void:
	var src: DroneSynth = DroneSynth.new(RATE, 2)
	_loud(src)
	src.set_param(&"depth", 1.0)
	var low: float = 0.0
	var high: float = 0.0
	for i: int in 60:
		src.render(int(RATE))
		low = minf(low, src.pitch_cents())
		high = maxf(high, src.pitch_cents())
	assert_gt(high - low, 20.0, "it wanders")
	assert_between(low, -DroneSynth.REACH_MAX_CENTS, 0.0)
	assert_between(high, 0.0, DroneSynth.REACH_MAX_CENTS)


func test_less_depth_means_a_narrower_wander() -> void:
	var calm: DroneSynth = DroneSynth.new(RATE, 2)
	var wild: DroneSynth = DroneSynth.new(RATE, 2)
	_loud(calm)
	_loud(wild)
	calm.set_param(&"depth", 0.0)
	wild.set_param(&"depth", 1.0)
	var calm_span: float = 0.0
	var wild_span: float = 0.0
	for i: int in 40:
		calm.render(int(RATE))
		wild.render(int(RATE))
		calm_span = maxf(calm_span, absf(calm.pitch_cents()))
		wild_span = maxf(wild_span, absf(wild.pitch_cents()))
	assert_between(calm_span, 0.0, DroneSynth.REACH_MIN_CENTS)
	assert_gt(wild_span, calm_span * 2.0)


func test_the_drone_pitch_never_jumps_between_blocks() -> void:
	var src: DroneSynth = DroneSynth.new(RATE, 2)
	_loud(src)
	src.set_param(&"depth", 1.0)
	var frames: PackedVector2Array = _render(src, 3.0)
	# A click would show as a large step between neighbours; a 55 Hz-ish tone
	# with a few partials changes by well under 0.3 per frame at 22 kHz.
	var worst: float = 0.0
	for i: int in range(1, frames.size()):
		worst = maxf(worst, absf(frames[i].x - frames[i - 1].x))
	assert_between(worst, 0.0, 0.3)


# Riser

func test_the_riser_partials_are_an_octave_apart_and_rise_together() -> void:
	var src: RiserSynth = RiserSynth.new(RATE, 1)
	_loud(src)
	src.set_param(&"speed", 0.5)
	var before: Array[float] = []
	for k: int in RiserSynth.PARTIALS:
		before.append(src.partial_hz(k))
	# Sorted by position, neighbours are an octave apart.
	var sorted_hz: Array[float] = before.duplicate()
	sorted_hz.sort()
	for k: int in range(1, sorted_hz.size()):
		assert_almost(sorted_hz[k] / sorted_hz[k - 1], 2.0, 0.001)
	_render(src, 1.0)
	for k: int in RiserSynth.PARTIALS:
		var now: float = src.partial_hz(k)
		# Half an octave up in one second at 0.5 oct/s (unless it wrapped).
		if now > before[k]:
			assert_almost(now / before[k], pow(2.0, 0.5), 0.01)


func test_the_riser_wraps_without_a_jump_because_the_ends_are_silent() -> void:
	var src: RiserSynth = RiserSynth.new(RATE, 1)
	_loud(src)
	src.set_param(&"speed", 0.5)
	var wrapped: int = 0
	var last_pos: Array[float] = []
	for k: int in RiserSynth.PARTIALS:
		last_pos.append(src.partial_position(k))
	for step: int in 700:
		src.render(441)
		for k: int in RiserSynth.PARTIALS:
			var pos: float = src.partial_position(k)
			if pos < last_pos[k] - 0.5:
				wrapped += 1
				# At the wrap the partial is at the top of the band, where its
				# level is nearly zero (one step earlier, and at the bottom now).
				assert_between(src.partial_level(k), 0.0, 0.02)
			last_pos[k] = pos
	assert_gt(float(wrapped), 3.0, "partials wrapped at least a few times")


func test_the_riser_keeps_a_steady_level_while_it_climbs() -> void:
	var src: RiserSynth = RiserSynth.new(RATE, 1)
	_loud(src)
	src.set_param(&"speed", 0.25)
	var levels: Array[float] = []
	for i: int in 24:
		levels.append(_rms(_render(src, 0.5)))
	var low: float = levels.min()
	var high: float = levels.max()
	assert_gt(low, 0.05)
	assert_between(high / low, 1.0, 1.35, "level ratio %.2f" % (high / low))


func test_a_negative_speed_makes_the_riser_fall() -> void:
	var src: RiserSynth = RiserSynth.new(RATE, 1)
	_loud(src)
	src.set_param(&"speed", -0.3)
	var start: float = src.partial_position(2)
	_render(src, 0.5)
	var moved: float = fposmod(src.partial_position(2) - start + 0.5, 1.0) - 0.5
	assert_true(moved < 0.0, "position fell")


# Wind

func test_wind_is_low_and_has_width() -> void:
	var src: WindSynth = WindSynth.new(RATE, 4)
	_loud(src)
	var frames: PackedVector2Array = _render(src, 4.0)
	assert_gt(_power_at(frames, 150.0), _power_at(frames, 5000.0) * 50.0)
	# The channels are not the same signal.
	var differ: int = 0
	for f: Vector2 in frames:
		if absf(f.x - f.y) > 0.01:
			differ += 1
	assert_gt(float(differ), float(frames.size()) * 0.5)


func test_the_wind_gusts_move_the_cutoff() -> void:
	var src: WindSynth = WindSynth.new(RATE, 4)
	_loud(src)
	src.set_param(&"amount", 1.0)
	var low: float = 1.0e9
	var high: float = 0.0
	for i: int in 80:
		src.render(int(RATE * 0.25))
		low = minf(low, src.cutoff_hz())
		high = maxf(high, src.cutoff_hz())
	assert_gt(high, low * 1.8, "cutoff %.0f to %.0f Hz" % [low, high])
	assert_between(low, 100.0, 2000.0)
	assert_between(high, 100.0, 2000.0)


func test_more_wind_amount_is_brighter() -> void:
	var soft: WindSynth = WindSynth.new(RATE, 4)
	var strong: WindSynth = WindSynth.new(RATE, 4)
	_loud(soft)
	_loud(strong)
	soft.set_param(&"amount", 0.0)
	strong.set_param(&"amount", 1.0)
	var soft_high: float = 0.0
	var strong_high: float = 0.0
	for i: int in 40:
		soft.render(int(RATE * 0.5))
		strong.render(int(RATE * 0.5))
		soft_high = maxf(soft_high, soft.cutoff_hz())
		strong_high = maxf(strong_high, strong.cutoff_hz())
	assert_gt(strong_high, soft_high * 1.5)


# Whispers

func test_no_whispers_at_zero_density() -> void:
	var src: WhisperSynth = WhisperSynth.new(RATE, 6)
	_loud(src)
	src.set_param(&"density", 0.0)
	_render(src, 10.0)
	assert_eq(src.bursts_started(), 0)
	assert_eq(src.active_bursts(), 0)


func test_whisper_bursts_come_at_about_the_set_density() -> void:
	var src: WhisperSynth = WhisperSynth.new(RATE, 6)
	_loud(src)
	src.set_param(&"density", 1.0)
	_render(src, 60.0)
	# One a second on average, though at most four sound at once.
	assert_between(float(src.bursts_started()), 35.0, 85.0)


func test_a_burst_ends_by_itself() -> void:
	var src: WhisperSynth = WhisperSynth.new(RATE, 6)
	_loud(src)
	src.set_param(&"density", 0.0)
	assert_true(src.trigger_burst(0.0, 2000.0, 0.4))
	assert_eq(src.active_bursts(), 1)
	_render(src, 0.3)
	assert_eq(src.active_bursts(), 1)
	_render(src, 0.3)
	assert_eq(src.active_bursts(), 0)


func test_a_burst_is_panned_to_its_side() -> void:
	for pan: float in [-1.0, 1.0]:
		var src: WhisperSynth = WhisperSynth.new(RATE, 6)
		_loud(src)
		src.set_param(&"density", 0.0)
		src.trigger_burst(pan, 2000.0, 0.6)
		var frames: PackedVector2Array = _render(src, 0.6)
		var left: float = _rms(frames, 0)
		var right: float = _rms(frames, 1)
		if pan < 0.0:
			assert_gt(left, 0.01)
			assert_between(right, 0.0, left * 0.05, "hard left")
		else:
			assert_gt(right, 0.01)
			assert_between(left, 0.0, right * 0.05, "hard right")


func test_a_centred_burst_is_equal_in_both_channels() -> void:
	var src: WhisperSynth = WhisperSynth.new(RATE, 6)
	_loud(src)
	src.set_param(&"density", 0.0)
	src.trigger_burst(0.0, 2000.0, 0.6)
	var frames: PackedVector2Array = _render(src, 0.6)
	assert_almost(_rms(frames, 0), _rms(frames, 1), 0.0001)


func test_at_most_four_bursts_sound_at_once() -> void:
	var src: WhisperSynth = WhisperSynth.new(RATE, 6)
	var accepted: int = 0
	for i: int in 8:
		if src.trigger_burst(0.0, 2000.0, 1.0):
			accepted += 1
	assert_eq(accepted, WhisperSynth.MAX_BURSTS)


func test_whispers_are_in_the_speech_band_not_the_low_end() -> void:
	var src: WhisperSynth = WhisperSynth.new(RATE, 6)
	_loud(src)
	src.set_param(&"density", 0.0)
	src.trigger_burst(-1.0, 2000.0, 0.8)
	var frames: PackedVector2Array = _render(src, 0.8)
	assert_gt(_power_at(frames, 2000.0), _power_at(frames, 100.0) * 10.0)
