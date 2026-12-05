extends TestCase

# MoveScorer: every factor of the technical design §6.2 formula, then pick().


func move(id: StringName = &"slash", weight: float = 1.0, tags: Array = []) -> BossMoveEntry:
	var action: ActionDefinition = ActionDefinition.new()
	action.action_id = id
	var e: BossMoveEntry = BossMoveEntry.new()
	e.action = action
	e.weight = weight
	e.min_distance = 2.0
	e.max_distance = 4.0
	e.max_angle_deg = 60.0
	e.tags = PackedStringArray(tags)
	return e


func context(distance: float = 3.0) -> MoveContext:
	var c: MoveContext = MoveContext.new()
	c.distance = distance
	return c


func picked_ids(pool: Array[BossMoveEntry], c: MoveContext, seed_value: int, times: int) -> Dictionary:
	# action_id -> how often it was picked.
	var rng: DeterministicRng = DeterministicRng.new(seed_value)
	var counts: Dictionary = {}
	for i: int in times:
		var e: BossMoveEntry = MoveScorer.pick(pool, c, rng)
		var id: StringName = e.action.action_id if e != null else &""
		var n: int = counts.get(id, 0)
		counts[id] = n + 1
	return counts


func test_score_is_the_weight_when_everything_fits() -> void:
	assert_almost(MoveScorer.score(move(&"a", 2.5), context()), 2.5)


func test_missing_entry_or_action_scores_zero() -> void:
	assert_almost(MoveScorer.score(null, context()), 0.0)
	assert_almost(MoveScorer.score(BossMoveEntry.new(), context()), 0.0)


func test_distance_fit_band_and_falloff() -> void:
	var e: BossMoveEntry = move()
	assert_almost(MoveScorer.distance_fit(e, 2.0), 1.0, 0.0001, "near edge")
	assert_almost(MoveScorer.distance_fit(e, 4.0), 1.0, 0.0001, "far edge")
	assert_almost(MoveScorer.distance_fit(e, 4.75), 0.5, 0.0001, "0.75 m too far")
	assert_almost(MoveScorer.distance_fit(e, 1.25), 0.5, 0.0001, "0.75 m too close")
	assert_almost(MoveScorer.distance_fit(e, 5.5), 0.0, 0.0001, "1.5 m too far")
	assert_almost(MoveScorer.distance_fit(e, 20.0), 0.0, 0.0001, "never negative")
	assert_almost(MoveScorer.score(e, context(4.75)), 0.5)


func test_angle_fit_uses_the_arc_on_both_sides() -> void:
	var e: BossMoveEntry = move()
	assert_almost(MoveScorer.angle_fit(e, 60.0), 1.0, 0.0001, "on the edge")
	assert_almost(MoveScorer.angle_fit(e, -45.0), 1.0, 0.0001, "other side")
	assert_almost(MoveScorer.angle_fit(e, 61.0), 0.0)
	assert_almost(MoveScorer.angle_fit(e, 340.0), 1.0, 0.0001, "wraps to -20")
	var c: MoveContext = context()
	c.angle_deg = 120.0
	assert_almost(MoveScorer.score(e, c), 0.0)
	e.max_angle_deg = 180.0
	c.angle_deg = 180.0
	assert_almost(MoveScorer.score(e, c), 1.0, 0.0001, "a full arc reaches behind")


func test_cooldown_blocks_only_that_move() -> void:
	var c: MoveContext = context()
	c.cooldowns = {&"slash": 0.5}
	assert_almost(MoveScorer.score(move(&"slash"), c), 0.0)
	assert_almost(MoveScorer.score(move(&"stab"), c), 1.0)
	c.cooldowns = {&"slash": 0.0}
	assert_almost(MoveScorer.score(move(&"slash"), c), 1.0)
	c.cooldowns = {&"slash": 0.00000001}
	assert_almost(MoveScorer.score(move(&"slash"), c), 1.0, 0.0001, "float leftovers count as ready")


func test_recency_after_a_repeat_and_at_the_limit() -> void:
	var e: BossMoveEntry = move(&"slash")
	e.max_consecutive = 3
	var c: MoveContext = context()
	c.last_action_id = &"slash"
	c.repeat_count = 1
	assert_almost(MoveScorer.score(e, c), 0.25)
	c.repeat_count = 2
	assert_almost(MoveScorer.score(e, c), 0.25)
	c.repeat_count = 3
	assert_almost(MoveScorer.score(e, c), 0.0)
	assert_almost(MoveScorer.score(move(&"stab"), c), 1.0, 0.0001, "other moves are untouched")
	e.max_consecutive = 1
	c.repeat_count = 1
	assert_almost(MoveScorer.score(e, c), 0.0, 0.0001, "never twice in a row")


func test_tier_gate() -> void:
	var e: BossMoveEntry = move()
	e.min_tier = 2
	var c: MoveContext = context()
	c.tier = 1
	assert_almost(MoveScorer.score(e, c), 0.0)
	c.tier = 2
	assert_almost(MoveScorer.score(e, c), 1.0)
	c.tier = 3
	assert_almost(MoveScorer.score(e, c), 1.0)


func test_gap_closer_is_boosted_only_at_range() -> void:
	var e: BossMoveEntry = move(&"lunge", 1.0, [MoveScorer.TAG_GAP_CLOSER])
	e.max_distance = 8.0
	assert_almost(MoveScorer.score(e, context(3.0)), 1.0)
	assert_almost(MoveScorer.score(e, context(6.0)), MoveScorer.GAP_CLOSER_BOOST)
	var plain: BossMoveEntry = move()
	plain.max_distance = 8.0
	assert_almost(MoveScorer.score(plain, context(6.0)), 1.0)
	var giant: MoveContext = context(6.0)
	giant.long_range = 7.0
	assert_almost(MoveScorer.score(e, giant), 1.0, 0.0001, "the brain sets what counts as range")


func test_punish_is_boosted_while_the_player_is_exposed() -> void:
	var e: BossMoveEntry = move(&"grab", 1.0, [MoveScorer.TAG_PUNISH])
	var c: MoveContext = context()
	assert_almost(MoveScorer.score(e, c), 1.0, 0.0001, "still a normal move otherwise")
	c.vulnerability_tag = &"heal"
	assert_almost(MoveScorer.score(e, c), MoveScorer.PUNISH_BOOST)
	assert_almost(MoveScorer.score(move(), c), 1.0, 0.0001, "untagged moves gain nothing")


func test_situation_moves_need_their_situation() -> void:
	var shake: BossMoveEntry = move(&"shake", 1.0, [MoveScorer.TAG_VS_CLIMBING])
	var anti_air: BossMoveEntry = move(&"upper", 1.0, [MoveScorer.TAG_VS_OVERHEAD])
	var contest: BossMoveEntry = move(&"swat", 1.0, [MoveScorer.TAG_VS_DEVICE])
	var c: MoveContext = context()
	for e: BossMoveEntry in [shake, anti_air, contest]:
		assert_almost(MoveScorer.score(e, c), 0.0, 0.0001, "%s outside its situation" % e.action.action_id)
	c.player_climbing = true
	assert_almost(MoveScorer.score(shake, c), MoveScorer.SITUATION_BOOST)
	assert_almost(MoveScorer.score(anti_air, c), 0.0)
	assert_almost(MoveScorer.score(contest, c), 0.0)
	c.player_climbing = false
	c.player_overhead = true
	assert_almost(MoveScorer.score(anti_air, c), MoveScorer.SITUATION_BOOST)
	c.player_overhead = false
	c.player_using_device = true
	assert_almost(MoveScorer.score(contest, c), MoveScorer.SITUATION_BOOST)


func test_a_move_for_two_situations_needs_one_of_them() -> void:
	var e: BossMoveEntry = move(&"sweep", 1.0, [MoveScorer.TAG_VS_CLIMBING, MoveScorer.TAG_VS_OVERHEAD])
	var c: MoveContext = context()
	c.player_overhead = true
	assert_almost(MoveScorer.score(e, c), MoveScorer.SITUATION_BOOST)
	c.player_climbing = true
	assert_almost(MoveScorer.score(e, c), MoveScorer.SITUATION_BOOST, 0.0001, "boosted once")


func test_factors_multiply() -> void:
	var e: BossMoveEntry = move(&"lunge", 2.0, [MoveScorer.TAG_GAP_CLOSER, MoveScorer.TAG_PUNISH])
	var c: MoveContext = context(4.75)
	c.vulnerability_tag = &"cast"
	c.last_action_id = &"lunge"
	c.repeat_count = 1
	var expected: float = 2.0 * 0.5 * 0.25 * MoveScorer.GAP_CLOSER_BOOST * MoveScorer.PUNISH_BOOST
	assert_almost(MoveScorer.score(e, c), expected)


func test_pick_returns_null_and_draws_nothing_when_no_move_fits() -> void:
	var rng: DeterministicRng = DeterministicRng.new(7)
	var before: int = rng.get_state()
	var empty: Array[BossMoveEntry] = []
	assert_null(MoveScorer.pick(empty, context(), rng))
	var far: Array[BossMoveEntry] = [move(), null]
	assert_null(MoveScorer.pick(far, context(30.0), rng))
	assert_eq(rng.get_state(), before)


func test_pick_only_chooses_among_the_best_three() -> void:
	# Listed out of score order, so the pool order cannot stand in for it.
	var pool: Array[BossMoveEntry] = [move(&"d", 1.0), move(&"a", 4.0), move(&"e", 0.5), move(&"c", 2.0), move(&"b", 3.0)]
	var counts: Dictionary = picked_ids(pool, context(), 11, 900)
	assert_false(counts.has(&"d"), "fourth best is never picked")
	assert_false(counts.has(&"e"), "fifth best is never picked")
	var a: int = counts.get(&"a", 0)
	var b: int = counts.get(&"b", 0)
	var c_count: int = counts.get(&"c", 0)
	assert_eq(a + b + c_count, 900)
	# Weights 4 : 3 : 2 of 900 picks.
	assert_between(float(a), 340.0, 460.0, "a")
	assert_between(float(b), 250.0, 350.0, "b")
	assert_between(float(c_count), 150.0, 250.0, "c")


func test_pick_breaks_ties_at_third_place_by_pool_order() -> void:
	var pool: Array[BossMoveEntry] = [move(&"first"), move(&"second"), move(&"third"), move(&"fourth")]
	var counts: Dictionary = picked_ids(pool, context(), 3, 300)
	assert_false(counts.has(&"fourth"))
	assert_eq(counts.size(), 3)


func test_pick_skips_moves_that_score_zero() -> void:
	var gated: BossMoveEntry = move(&"gated", 100.0)
	gated.min_tier = 3
	var pool: Array[BossMoveEntry] = [gated, move(&"open", 0.1)]
	assert_eq(picked_ids(pool, context(), 5, 50), {&"open": 50})


func test_same_seed_gives_the_same_choices() -> void:
	var pool: Array[BossMoveEntry] = [move(&"a"), move(&"b"), move(&"c")]
	var first: DeterministicRng = DeterministicRng.new(1234)
	var second: DeterministicRng = DeterministicRng.new(1234)
	for i: int in 40:
		var x: BossMoveEntry = MoveScorer.pick(pool, context(), first)
		var y: BossMoveEntry = MoveScorer.pick(pool, context(), second)
		assert_eq(x.action.action_id, y.action.action_id, "pick %d" % i)
