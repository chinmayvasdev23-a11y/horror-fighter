extends TestCase

# BranchEvaluator: every BranchRule.Condition, then choose().


func rule(condition: BranchRule.Condition, probability: float = 1.0, marker: int = 0) -> BranchRule:
	var r: BranchRule = BranchRule.new()
	r.condition = condition
	r.probability = probability
	r.marker_index = marker
	r.next_action = ActionDefinition.new()
	r.next_action.action_id = &"follow_up"
	return r


func matches(r: BranchRule, c: BranchContext) -> bool:
	return BranchEvaluator.matches(r, c)


func test_a_missing_rule_never_matches() -> void:
	assert_false(matches(null, BranchContext.new()))


func test_always() -> void:
	assert_true(matches(rule(BranchRule.Condition.ALWAYS), BranchContext.new()))


func test_distance_band() -> void:
	var r: BranchRule = rule(BranchRule.Condition.DISTANCE_BAND)
	r.min_value = 2.0
	r.max_value = 4.0
	var c: BranchContext = BranchContext.new()
	for inside: float in [2.0, 3.0, 4.0]:
		c.distance = inside
		assert_true(matches(r, c), "%.1f m" % inside)
	for outside: float in [0.0, 1.9, 4.1]:
		c.distance = outside
		assert_false(matches(r, c), "%.1f m" % outside)


func test_angle_over_counts_both_sides() -> void:
	var r: BranchRule = rule(BranchRule.Condition.ANGLE_OVER)
	r.min_value = 60.0
	var c: BranchContext = BranchContext.new()
	for inside: float in [60.0, -60.0, 135.0, -135.0, 180.0]:
		c.angle_deg = inside
		assert_true(matches(r, c), "%.0f degrees" % inside)
	for outside: float in [0.0, 59.0, -59.0]:
		c.angle_deg = outside
		assert_false(matches(r, c), "%.0f degrees" % outside)
	r.max_value = 90.0
	c.angle_deg = 120.0
	assert_false(matches(r, c), "above max_value")


func test_player_dodged_left() -> void:
	var r: BranchRule = rule(BranchRule.Condition.PLAYER_DODGED_LEFT)
	var c: BranchContext = BranchContext.new()
	assert_false(matches(r, c), "no dodge")
	c.player_dodge = BranchContext.Dodge.LEFT
	assert_true(matches(r, c))
	c.player_dodge = BranchContext.Dodge.RIGHT
	assert_false(matches(r, c))


func test_player_dodged_right() -> void:
	var r: BranchRule = rule(BranchRule.Condition.PLAYER_DODGED_RIGHT)
	var c: BranchContext = BranchContext.new()
	assert_false(matches(r, c), "no dodge")
	c.player_dodge = BranchContext.Dodge.RIGHT
	assert_true(matches(r, c))
	c.player_dodge = BranchContext.Dodge.LEFT
	assert_false(matches(r, c))


func test_player_dodged_back() -> void:
	var r: BranchRule = rule(BranchRule.Condition.PLAYER_DODGED_BACK)
	var c: BranchContext = BranchContext.new()
	assert_false(matches(r, c), "no dodge")
	c.player_dodge = BranchContext.Dodge.BACK
	assert_true(matches(r, c))
	c.player_dodge = BranchContext.Dodge.FORWARD
	assert_false(matches(r, c))


func test_player_healing() -> void:
	var r: BranchRule = rule(BranchRule.Condition.PLAYER_HEALING)
	var c: BranchContext = BranchContext.new()
	assert_false(matches(r, c))
	c.vulnerability_tag = &"cast"
	assert_false(matches(r, c), "exposed by something else")
	c.vulnerability_tag = &"heal"
	assert_true(matches(r, c))


func test_player_guarding() -> void:
	var r: BranchRule = rule(BranchRule.Condition.PLAYER_GUARDING)
	var c: BranchContext = BranchContext.new()
	assert_false(matches(r, c))
	c.player_guarding = true
	assert_true(matches(r, c))


func test_player_airborne() -> void:
	var r: BranchRule = rule(BranchRule.Condition.PLAYER_AIRBORNE)
	var c: BranchContext = BranchContext.new()
	assert_false(matches(r, c))
	c.player_airborne = true
	assert_true(matches(r, c))


func test_player_behind() -> void:
	var r: BranchRule = rule(BranchRule.Condition.PLAYER_BEHIND)
	var c: BranchContext = BranchContext.new()
	for behind: float in [120.0, -120.0, 180.0, 200.0]:
		c.angle_deg = behind
		assert_true(matches(r, c), "%.0f degrees" % behind)
	for beside: float in [0.0, 90.0, -119.0]:
		c.angle_deg = beside
		assert_false(matches(r, c), "%.0f degrees" % beside)


func test_device_state() -> void:
	var r: BranchRule = rule(BranchRule.Condition.DEVICE_STATE)
	r.device_id = &"sword"
	r.device_state = &"pulled"
	var c: BranchContext = BranchContext.new()
	assert_false(matches(r, c), "a device the boss does not know about")
	c.device_states = {&"sword": &"stuck"}
	assert_false(matches(r, c))
	c.device_states = {&"ballista": &"pulled"}
	assert_false(matches(r, c), "another device in that state")
	c.device_states = {&"sword": &"pulled"}
	assert_true(matches(r, c))


func test_part_broken() -> void:
	var r: BranchRule = rule(BranchRule.Condition.PART_BROKEN)
	r.part_id = &"left_arm"
	var c: BranchContext = BranchContext.new()
	assert_false(matches(r, c))
	c.broken_parts = [&"right_arm"]
	assert_false(matches(r, c))
	c.broken_parts = [&"right_arm", &"left_arm"]
	assert_true(matches(r, c))


func test_actor_down() -> void:
	var r: BranchRule = rule(BranchRule.Condition.ACTOR_DOWN)
	r.actor_key = &"sister_1"
	var c: BranchContext = BranchContext.new()
	assert_false(matches(r, c))
	c.downed_actors = [&"sister_2"]
	assert_false(matches(r, c))
	c.downed_actors = [&"sister_1"]
	assert_true(matches(r, c))


func test_player_climbing() -> void:
	var r: BranchRule = rule(BranchRule.Condition.PLAYER_CLIMBING)
	var c: BranchContext = BranchContext.new()
	assert_false(matches(r, c))
	c.player_climbing = true
	assert_true(matches(r, c))


func test_choose_takes_only_this_markers_rules() -> void:
	var first: BranchRule = rule(BranchRule.Condition.ALWAYS, 1.0, 0)
	var second: BranchRule = rule(BranchRule.Condition.ALWAYS, 1.0, 1)
	var rules: Array[BranchRule] = [first, second]
	var c: BranchContext = BranchContext.new()
	var rng: DeterministicRng = DeterministicRng.new(1)
	assert_true(BranchEvaluator.choose(rules, 0, c, rng) == first)
	assert_true(BranchEvaluator.choose(rules, 1, c, rng) == second)
	assert_true(BranchEvaluator.choose(rules, 2, c, rng) == null)


func test_choose_takes_the_first_rule_that_holds() -> void:
	var guarding: BranchRule = rule(BranchRule.Condition.PLAYER_GUARDING)
	var airborne: BranchRule = rule(BranchRule.Condition.PLAYER_AIRBORNE)
	var otherwise: BranchRule = rule(BranchRule.Condition.ALWAYS)
	var rules: Array[BranchRule] = [null, guarding, airborne, otherwise]
	var c: BranchContext = BranchContext.new()
	var rng: DeterministicRng = DeterministicRng.new(1)
	assert_true(BranchEvaluator.choose(rules, 0, c, rng) == otherwise)
	c.player_airborne = true
	assert_true(BranchEvaluator.choose(rules, 0, c, rng) == airborne)
	c.player_guarding = true
	assert_true(BranchEvaluator.choose(rules, 0, c, rng) == guarding, "written first")


func test_choose_skips_a_rule_without_a_next_action() -> void:
	var broken: BranchRule = rule(BranchRule.Condition.ALWAYS)
	broken.next_action = null
	var rules: Array[BranchRule] = [broken]
	assert_true(BranchEvaluator.choose(rules, 0, BranchContext.new(), DeterministicRng.new(1)) == null)


func test_choose_rolls_the_probability() -> void:
	var rules: Array[BranchRule] = [rule(BranchRule.Condition.ALWAYS, 0.3)]
	var c: BranchContext = BranchContext.new()
	var rng: DeterministicRng = DeterministicRng.new(7)
	var chosen: int = 0
	for i: int in 2000:
		if BranchEvaluator.choose(rules, 0, c, rng) != null:
			chosen += 1
	assert_between(float(chosen) / 2000.0, 0.26, 0.34)


func test_choose_falls_through_a_failed_roll() -> void:
	var never: BranchRule = rule(BranchRule.Condition.ALWAYS, 0.0)
	var then: BranchRule = rule(BranchRule.Condition.ALWAYS, 1.0)
	var rules: Array[BranchRule] = [never, then]
	assert_true(BranchEvaluator.choose(rules, 0, BranchContext.new(), DeterministicRng.new(1)) == then)


func test_choose_draws_only_for_rules_that_hold() -> void:
	# A rule for another marker, or whose condition fails, must not shift the
	# encounter's rolls.
	var rules: Array[BranchRule] = [
		rule(BranchRule.Condition.ALWAYS, 0.5, 1),
		rule(BranchRule.Condition.PLAYER_GUARDING, 0.5),
		rule(BranchRule.Condition.ALWAYS, 1.0),
	]
	var rng: DeterministicRng = DeterministicRng.new(3)
	var before: int = rng.get_state()
	assert_true(BranchEvaluator.choose(rules, 0, BranchContext.new(), rng) == rules[2])
	assert_true(rng.get_state() == before)


func test_choose_replays_with_the_same_seed() -> void:
	var rules: Array[BranchRule] = [rule(BranchRule.Condition.ALWAYS, 0.5)]
	var c: BranchContext = BranchContext.new()
	var first: DeterministicRng = DeterministicRng.new(11)
	var second: DeterministicRng = DeterministicRng.new(11)
	var differences: int = 0
	for i: int in 50:
		if BranchEvaluator.choose(rules, 0, c, first) != BranchEvaluator.choose(rules, 0, c, second):
			differences += 1
	assert_eq(differences, 0)


func test_dodge_directions_are_the_facing_players_own() -> void:
	# The boss at the origin, the player 5 m along +Z and so facing -Z: the
	# player's left is -X.
	var boss: Vector3 = Vector3.ZERO
	var player: Vector3 = Vector3(0.0, 0.0, 5.0)
	assert_eq(BranchContext.dodge_from(Vector3.LEFT, player, boss), BranchContext.Dodge.LEFT)
	assert_eq(BranchContext.dodge_from(Vector3.RIGHT, player, boss), BranchContext.Dodge.RIGHT)
	assert_eq(BranchContext.dodge_from(Vector3.BACK, player, boss), BranchContext.Dodge.BACK, "+Z is away")
	assert_eq(BranchContext.dodge_from(Vector3.FORWARD, player, boss), BranchContext.Dodge.FORWARD)
	# Turned round the boss: the player along +X faces -X, so their left is +Z.
	var aside: Vector3 = Vector3(5.0, 0.0, 0.0)
	assert_eq(BranchContext.dodge_from(Vector3(0.0, 0.0, 1.0), aside, boss), BranchContext.Dodge.LEFT)
	assert_eq(BranchContext.dodge_from(Vector3(1.0, 0.0, 0.0), aside, boss), BranchContext.Dodge.BACK)


func test_dodge_sectors_and_height() -> void:
	var boss: Vector3 = Vector3(0.0, 3.0, 0.0)
	var player: Vector3 = Vector3(0.0, 0.0, 5.0)
	var mostly_back: Vector3 = Vector3(-0.5, 0.0, 1.0)
	var mostly_side: Vector3 = Vector3(-1.0, 0.0, 0.5)
	assert_eq(BranchContext.dodge_from(mostly_back, player, boss), BranchContext.Dodge.BACK)
	assert_eq(BranchContext.dodge_from(mostly_side, player, boss), BranchContext.Dodge.LEFT)
	assert_eq(BranchContext.dodge_from(Vector3(0.1, 5.0, 1.0), player, boss), BranchContext.Dodge.BACK, "height ignored")
	assert_eq(BranchContext.dodge_from(Vector3.ZERO, player, boss), BranchContext.Dodge.NONE)
	assert_eq(BranchContext.dodge_from(Vector3.LEFT, boss, boss), BranchContext.Dodge.NONE)


func test_new_conditions_need_their_ids() -> void:
	var device: BranchRule = rule(BranchRule.Condition.DEVICE_STATE)
	assert_not_empty(device.validate())
	device.device_id = &"sword"
	assert_not_empty(device.validate(), "no state yet")
	device.device_state = &"pulled"
	assert_empty(device.validate())
	var part: BranchRule = rule(BranchRule.Condition.PART_BROKEN)
	assert_not_empty(part.validate())
	part.part_id = &"left_arm"
	assert_empty(part.validate())
	var actor: BranchRule = rule(BranchRule.Condition.ACTOR_DOWN)
	assert_not_empty(actor.validate())
	actor.actor_key = &"sister_1"
	assert_empty(actor.validate())
