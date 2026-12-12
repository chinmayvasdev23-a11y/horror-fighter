extends TestCase

var config: RunConfig = RunConfig.new()


func _plan(length: int = 13) -> RunPlan:
	return RunPlan.create(config, length, 1234, 1)


func test_create_checks_length_seed_and_playthrough() -> void:
	assert_not_null(RunPlan.create(config, 13, 0, 1))
	assert_not_null(RunPlan.create(config, 29, RunPlan.MAX_SEED, 3))
	assert_null(RunPlan.create(config, 14, 5, 1), "14 is not a run length")
	assert_null(RunPlan.create(config, 13, -1, 1))
	assert_null(RunPlan.create(config, 13, RunPlan.MAX_SEED + 1, 1))
	assert_null(RunPlan.create(config, 13, 5, 0))
	assert_null(RunPlan.create(null, 13, 5, 1))


func test_new_plan_is_at_the_start() -> void:
	var plan: RunPlan = _plan(17)
	assert_eq(plan.boss_index(), 0)
	assert_eq(plan.remaining(), 17)
	assert_almost(plan.progress(), 0.0)
	assert_false(plan.is_over())
	assert_eq(plan.current_boss, &"")


func test_victory_adds_to_defeated_and_advances_progress() -> void:
	var plan: RunPlan = _plan()
	assert_eq(plan.begin_encounter(&"duelist"), 0)
	assert_eq(plan.current_boss, &"duelist")
	assert_true(plan.finish_encounter(&"duelist", Encounter.OUTCOME_VICTORY))
	assert_eq(plan.defeated, [&"duelist"] as Array[StringName])
	assert_eq(plan.boss_index(), 1)
	assert_eq(plan.current_boss, &"")
	assert_almost(plan.progress(), 1.0 / 13.0)
	assert_true(plan.is_defeated(&"duelist"))


func test_defeat_is_another_attempt_not_the_end() -> void:
	var plan: RunPlan = _plan()
	assert_eq(plan.begin_encounter(&"giant"), 0)
	assert_true(plan.finish_encounter(&"giant", Encounter.OUTCOME_DEFEAT))
	assert_false(plan.is_over())
	assert_eq(plan.attempts_at(&"giant"), 1)
	assert_eq(plan.boss_index(), 0)
	assert_eq(plan.begin_encounter(&"giant"), 1)
	assert_true(plan.finish_encounter(&"giant", Encounter.OUTCOME_VICTORY))
	assert_eq(plan.attempts_at(&"giant"), 1)


func test_a_boss_appears_once_per_run() -> void:
	var plan: RunPlan = _plan()
	plan.begin_encounter(&"duelist")
	plan.finish_encounter(&"duelist", Encounter.OUTCOME_VICTORY)
	assert_eq(plan.begin_encounter(&"duelist"), -1)
	assert_eq(plan.begin_encounter(&""), -1)


func test_only_one_fight_is_open_at_a_time() -> void:
	var plan: RunPlan = _plan()
	plan.begin_encounter(&"a")
	assert_eq(plan.begin_encounter(&"b"), -1)
	assert_eq(plan.current_boss, &"a")


func test_restarting_the_open_fight_counts_a_failed_attempt() -> void:
	var plan: RunPlan = _plan()
	assert_eq(plan.begin_encounter(&"a"), 0)
	assert_eq(plan.begin_encounter(&"a"), 1, "leaving a fight and returning is a retry")
	assert_eq(plan.attempts_at(&"a"), 1)


func test_finish_needs_the_open_fight_and_a_known_result() -> void:
	var plan: RunPlan = _plan()
	assert_false(plan.finish_encounter(&"a", Encounter.OUTCOME_VICTORY), "no fight is open")
	plan.begin_encounter(&"a")
	assert_false(plan.finish_encounter(&"b", Encounter.OUTCOME_VICTORY), "wrong boss")
	assert_false(plan.finish_encounter(&"a", &"draw"), "unknown result")
	assert_eq(plan.current_boss, &"a")
	assert_eq(plan.boss_index(), 0)


func test_last_victory_completes_the_run() -> void:
	var plan: RunPlan = _plan()
	for i: int in 13:
		var id: StringName = StringName("boss_%d" % i)
		assert_false(plan.is_over())
		plan.begin_encounter(id)
		plan.finish_encounter(id, Encounter.OUTCOME_VICTORY)
	assert_true(plan.is_over())
	assert_eq(plan.outcome, RunPlan.OUTCOME_COMPLETE)
	assert_almost(plan.progress(), 1.0)
	assert_eq(plan.remaining(), 0)
	assert_eq(plan.begin_encounter(&"extra"), -1)


func test_end_rules() -> void:
	var plan: RunPlan = _plan()
	assert_false(plan.end(RunPlan.OUTCOME_COMPLETE), "cannot complete before the last boss")
	assert_false(plan.end(&"nonsense"))
	plan.begin_encounter(&"a")
	assert_true(plan.end(RunPlan.OUTCOME_ABANDONED))
	assert_eq(plan.current_boss, &"", "an abandoned run has no open fight")
	assert_eq(plan.outcome, RunPlan.OUTCOME_ABANDONED)
	assert_false(plan.end(RunPlan.OUTCOME_ABANDONED), "a run ends once")


func test_round_trip_through_json() -> void:
	var plan: RunPlan = RunPlan.create(config, 23, 987654321, 4)
	plan.begin_encounter(&"a")
	plan.finish_encounter(&"a", Encounter.OUTCOME_DEFEAT)
	plan.begin_encounter(&"a")
	plan.finish_encounter(&"a", Encounter.OUTCOME_VICTORY)
	plan.begin_encounter(&"b")
	var parsed: Variant = JSON.parse_string(JSON.stringify(plan.to_dict()))
	assert_true(parsed is Dictionary)
	var copy: RunPlan = RunPlan.from_dict(parsed, config)
	assert_not_null(copy)
	assert_eq(copy.playthrough, 4)
	assert_eq(copy.length, 23)
	assert_eq(copy.run_seed, 987654321)
	assert_eq(copy.defeated, [&"a"] as Array[StringName])
	assert_eq(copy.attempts_at(&"a"), 1)
	assert_eq(copy.current_boss, &"b")
	assert_eq(copy.outcome, RunPlan.OUTCOME_NONE)


func test_from_dict_rejects_damaged_data() -> void:
	var good: Dictionary = _plan().to_dict()
	assert_not_null(RunPlan.from_dict(good, config))
	var cases: Array[Dictionary] = []
	for key: String in ["length", "seed", "defeated"]:
		var missing: Dictionary = good.duplicate(true)
		missing.erase(key)
		cases.append(missing)
	var bad_length: Dictionary = good.duplicate(true)
	bad_length["length"] = 14
	cases.append(bad_length)
	var fractional: Dictionary = good.duplicate(true)
	fractional["seed"] = 1.5
	cases.append(fractional)
	var huge_seed: Dictionary = good.duplicate(true)
	huge_seed["seed"] = RunPlan.MAX_SEED + 1
	cases.append(huge_seed)
	var repeated: Dictionary = good.duplicate(true)
	repeated["defeated"] = ["a", "a"]
	cases.append(repeated)
	var too_many: Dictionary = good.duplicate(true)
	var names: Array = []
	for i: int in 14:
		names.append("b%d" % i)
	too_many["defeated"] = names
	cases.append(too_many)
	var not_a_name: Dictionary = good.duplicate(true)
	not_a_name["defeated"] = [5]
	cases.append(not_a_name)
	var negative: Dictionary = good.duplicate(true)
	negative["failed_attempts"] = {"a": -1}
	cases.append(negative)
	var open_and_defeated: Dictionary = good.duplicate(true)
	open_and_defeated["defeated"] = ["a"]
	open_and_defeated["current_boss"] = "a"
	cases.append(open_and_defeated)
	var early_complete: Dictionary = good.duplicate(true)
	early_complete["outcome"] = "complete"
	cases.append(early_complete)
	var unknown_outcome: Dictionary = good.duplicate(true)
	unknown_outcome["outcome"] = "won"
	cases.append(unknown_outcome)
	for i: int in cases.size():
		assert_null(RunPlan.from_dict(cases[i], config), "case %d should be rejected" % i)
	assert_null(RunPlan.from_dict({}, config))


func test_finished_run_with_missing_boss_count_is_rejected() -> void:
	var data: Dictionary = _plan().to_dict()
	var names: Array = []
	for i: int in 13:
		names.append("b%d" % i)
	data["defeated"] = names
	assert_null(RunPlan.from_dict(data, config), "all bosses down but no outcome")
	data["outcome"] = "complete"
	assert_not_null(RunPlan.from_dict(data, config))
