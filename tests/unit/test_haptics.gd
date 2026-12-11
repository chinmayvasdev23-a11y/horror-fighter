extends TestCase


func _hit(outcome: HitResult.Outcome, reaction: HitFeel.Reaction, damage: float = 30.0, attacker: StringName = &"boss", defender: StringName = &"player") -> HitResult:
	var r: HitResult = HitResult.new()
	r.outcome = outcome
	r.reaction = reaction
	r.hp_damage = damage
	r.attacker_id = attacker
	r.defender_id = defender
	return r


func _pattern_for(r: HitResult, out_scale: Array[float]) -> HapticPattern:
	return HapticPatterns.for_hit(r, &"player", out_scale)


func test_hit_tiers_pick_their_patterns() -> void:
	var s: Array[float] = []
	assert_eq(_pattern_for(_hit(HitResult.Outcome.HIT, HitFeel.Reaction.LIGHT), s).id, &"light_tap")
	assert_eq(_pattern_for(_hit(HitResult.Outcome.HIT, HitFeel.Reaction.HEAVY), s).id, &"heavy_thump")
	assert_eq(_pattern_for(_hit(HitResult.Outcome.HIT, HitFeel.Reaction.CRITICAL), s).id, &"critical_double")
	assert_eq(_pattern_for(_hit(HitResult.Outcome.DEFLECTED, HitFeel.Reaction.NONE), s).id, &"deflect_click")
	assert_eq(_pattern_for(_hit(HitResult.Outcome.GUARDED, HitFeel.Reaction.NONE), s).id, &"guard_crackle")
	assert_eq(_pattern_for(_hit(HitResult.Outcome.GUARD_BROKEN, HitFeel.Reaction.NONE), s).id, &"heavy_thump")
	assert_eq(_pattern_for(_hit(HitResult.Outcome.KILLED, HitFeel.Reaction.LIGHT), s).id, &"critical_double")


func test_evades_and_other_fights_are_silent() -> void:
	var s: Array[float] = []
	assert_null(_pattern_for(_hit(HitResult.Outcome.EVADED, HitFeel.Reaction.NONE), s))
	assert_null(_pattern_for(_hit(HitResult.Outcome.PERFECT_EVADE, HitFeel.Reaction.NONE), s))
	assert_null(_pattern_for(_hit(HitResult.Outcome.HIT, HitFeel.Reaction.LIGHT, 30.0, &"boss", &"bystander"), s))


func test_damage_scales_strength_and_dealt_hits_are_softer() -> void:
	var s: Array[float] = []
	_pattern_for(_hit(HitResult.Outcome.HIT, HitFeel.Reaction.LIGHT, 0.0), s)
	var weak: float = s[0]
	_pattern_for(_hit(HitResult.Outcome.HIT, HitFeel.Reaction.LIGHT, 200.0), s)
	var strong: float = s[0]
	assert_almost(weak, HapticPatterns.HIT_SCALE_MIN)
	assert_almost(strong, 1.0)
	_pattern_for(_hit(HitResult.Outcome.HIT, HitFeel.Reaction.LIGHT, 200.0, &"player", &"boss"), s)
	assert_almost(s[0], HapticPatterns.DEALT_SCALE)


func test_patterns_are_valid_and_critical_has_two_hits() -> void:
	var all: Array[HapticPattern] = [
		HapticPatterns.light_tap(), HapticPatterns.heavy_thump(), HapticPatterns.critical_double(),
		HapticPatterns.deflect_click(), HapticPatterns.guard_crackle(), HapticPatterns.heartbeat_beat(),
		HapticPatterns.footstep(5.0),
	]
	for p: HapticPattern in all:
		assert_not_empty(p.pulses, "%s has pulses" % p.id)
		assert_gt(p.duration(), 0.0)
		for pulse: Vector4 in p.pulses:
			assert_between(pulse.z, 0.0, 1.0)
			assert_between(pulse.w, 0.0, 1.0)
	assert_eq(HapticPatterns.critical_double().pulses.size(), 2)
	assert_lt(HapticPatterns.deflect_click().duration(), HapticPatterns.heavy_thump().duration(), "the click is crisper than the thump")


func test_pattern_sample_follows_pulses() -> void:
	var p: HapticPattern = HapticPatterns.critical_double()
	assert_eq(p.sample(0.05), Vector2(0.6, 1.0))
	assert_eq(p.sample(0.13), Vector2.ZERO, "gap between the two hits")
	assert_eq(p.sample(0.2), Vector2(0.6, 1.0))
	assert_eq(p.sample(p.duration() + 0.01), Vector2.ZERO)


func test_player_plays_and_ends() -> void:
	var hp: HapticPlayer = HapticPlayer.new()
	assert_true(hp.play(HapticPatterns.light_tap()))
	var first: Vector2 = hp.tick(0.016)
	assert_almost(first.x, 0.35)
	for i: int in 20:
		hp.tick(0.016)
	assert_eq(hp.tick(0.016), Vector2.ZERO)
	assert_eq(hp.voice_count(), 0)


func test_delay_holds_the_pattern_back_and_is_capped() -> void:
	var hp: HapticPlayer = HapticPlayer.new()
	hp.play(HapticPatterns.deflect_click(), 1.0, 0.05)
	assert_eq(hp.tick(0.03), Vector2.ZERO, "still waiting")
	assert_eq(hp.tick(0.03), Vector2.ZERO, "still waiting")
	assert_eq(hp.tick(0.03), Vector2(0.8, 0.0), "started after the delay")
	var capped: HapticPlayer = HapticPlayer.new()
	capped.play(HapticPatterns.deflect_click(), 1.0, 5.0)
	capped.tick(HapticPlayer.MAX_DELAY)
	assert_gt(capped.tick(0.01).x, 0.0, "delay never exceeds 75 ms")


func test_master_scales_and_zero_turns_off() -> void:
	var hp: HapticPlayer = HapticPlayer.new()
	hp.master = 0.5
	hp.play(HapticPatterns.heavy_thump())
	assert_vec2_close(hp.tick(0.016), Vector2(0.2, 0.3))
	hp.master = 0.0
	assert_eq(hp.tick(0.016), Vector2.ZERO)
	assert_false(hp.play(HapticPatterns.heavy_thump()), "nothing is queued while off")
	assert_eq(hp.voice_count(), 0)


func test_same_pattern_restarts_and_voices_are_capped() -> void:
	var hp: HapticPlayer = HapticPlayer.new()
	hp.play(HapticPatterns.light_tap())
	hp.tick(0.05)
	hp.play(HapticPatterns.light_tap())
	assert_eq(hp.voice_count(), 1, "a retrigger restarts, it does not stack")
	hp.play(HapticPatterns.heavy_thump())
	hp.play(HapticPatterns.critical_double())
	hp.play(HapticPatterns.guard_crackle())
	assert_eq(hp.voice_count(), HapticPlayer.MAX_VOICES)
	assert_true(hp.play(HapticPatterns.deflect_click()), "a higher priority pattern pushes out the weakest")
	assert_eq(hp.voice_count(), HapticPlayer.MAX_VOICES)


func test_a_low_priority_pattern_cannot_displace_loud_ones() -> void:
	var hp: HapticPlayer = HapticPlayer.new()
	hp.play(HapticPatterns.critical_double())
	hp.play(HapticPatterns.deflect_click())
	hp.play(HapticPatterns.heavy_thump())
	hp.play(HapticPatterns.footstep(1.0))
	assert_eq(hp.voice_count(), HapticPlayer.MAX_VOICES)
	assert_false(hp.play(HapticPatterns.heartbeat_beat()), "priority 0 loses to four busy voices")


func test_heartbeat_runs_only_when_low_and_faster_as_hp_falls() -> void:
	var hp: HapticPlayer = HapticPlayer.new()
	hp.set_hp_ratio(0.8)
	assert_false(hp.heartbeat_active())
	hp.set_hp_ratio(0.29)
	assert_true(hp.heartbeat_active())
	var slow: float = hp.heartbeat_interval()
	hp.set_hp_ratio(0.05)
	assert_lt(hp.heartbeat_interval(), slow)
	assert_between(hp.heartbeat_interval(), HapticPlayer.HEARTBEAT_FAST_INTERVAL, HapticPlayer.HEARTBEAT_SLOW_INTERVAL)
	hp.set_hp_ratio(0.0)
	assert_false(hp.heartbeat_active(), "no heartbeat once dead")


func test_heartbeat_beats_on_the_strong_motor_and_obeys_its_setting() -> void:
	var hp: HapticPlayer = HapticPlayer.new()
	hp.set_hp_ratio(0.1)
	var peak: float = 0.0
	var beats: int = 0
	var was_on: bool = false
	for i: int in 180:
		var out: Vector2 = hp.tick(1.0 / 60.0)
		peak = maxf(peak, out.y)
		var on: bool = out.y > 0.0
		if on and not was_on:
			beats += 1
		was_on = on
	assert_gt(peak, 0.3)
	assert_gt(beats, 3, "several beats in three seconds")
	hp.clear()
	hp.heartbeat_enabled = false
	var silent: float = 0.0
	for i: int in 120:
		silent = maxf(silent, hp.tick(1.0 / 60.0).length())
	assert_almost(silent, 0.0, 0.0001, "heartbeat setting off")


func test_grip_rumble_rises_with_strain_and_stops() -> void:
	var hp: HapticPlayer = HapticPlayer.new()
	assert_eq(hp.tick(0.016), Vector2.ZERO, "not climbing")
	hp.set_grip(0.0)
	var easy: float = hp.tick(0.016).x
	hp.set_grip(1.0)
	var hard: float = hp.tick(0.016).x
	assert_gt(easy, 0.0)
	assert_gt(hard, easy)
	hp.set_grip(-1.0)
	assert_eq(hp.tick(0.016), Vector2.ZERO)
	hp.master = 0.0
	hp.set_grip(1.0)
	assert_eq(hp.tick(0.016), Vector2.ZERO, "grip also obeys comfort/haptics")


func test_footstep_fades_with_distance_and_weight() -> void:
	var near: HapticPattern = HapticPatterns.footstep(2.0)
	var far: HapticPattern = HapticPatterns.footstep(40.0)
	assert_gt(near.sample(0.05).y, far.sample(0.05).y)
	assert_null(HapticPatterns.footstep(HapticPatterns.FOOTSTEP_RANGE), "out of range")
	assert_null(HapticPatterns.footstep(500.0))
	assert_gt(HapticPatterns.footstep_scale(10.0, 1.0), HapticPatterns.footstep_scale(10.0, 0.5))
	assert_between(HapticPatterns.footstep_scale(0.0, 3.0), 0.0, 1.0)


func assert_vec2_close(actual: Vector2, expected: Vector2, tolerance: float = 0.0001) -> void:
	assert_true(actual.distance_to(expected) <= tolerance, "expected %s, got %s" % [expected, actual])
