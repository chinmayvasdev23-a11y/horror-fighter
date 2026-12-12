extends TestCase

var world: WorldState = WorldState.new()


func test_unset_variable_reads_zero_and_unset_flag_is_false() -> void:
	assert_almost(world.var_value(&"kills"), 0.0)
	assert_false(world.has_flag(&"saw_mirror"))
	assert_false(world.has_var(&"kills"))


func test_set_var_accepts_numbers_and_bools_only() -> void:
	assert_true(world.set_var(&"kills", 3))
	assert_true(world.set_var(&"fear", 0.5))
	assert_true(world.set_var(&"lit", true))
	assert_false(world.set_var(&"name", "text"), "strings are not variables")
	assert_false(world.set_var(&"", 1), "empty name")
	assert_false(world.set_var(StringName("x".repeat(WorldState.MAX_NAME_LENGTH + 1)), 1), "name too long")
	assert_almost(world.var_value(&"kills"), 3.0)
	assert_almost(world.var_value(&"fear"), 0.5)
	assert_almost(world.var_value(&"lit"), 1.0)
	assert_false(world.has_var(&"name"))


func test_add_to_var_keeps_ints_whole_and_counts_from_zero() -> void:
	assert_true(world.add_to_var(&"kills", 1))
	assert_true(world.add_to_var(&"kills", 2))
	assert_eq(world.run_vars[&"kills"], 3)
	assert_true(typeof(world.run_vars[&"kills"]) == TYPE_INT)
	assert_true(world.add_to_var(&"kills", 0.5))
	assert_almost(world.var_value(&"kills"), 3.5)
	assert_false(world.add_to_var(&"", 1))


func test_flag_is_set_in_either_scope_and_clearable() -> void:
	world.set_flag(&"in_run")
	world.set_flag(&"in_profile", WorldState.Scope.PROFILE)
	assert_true(world.has_flag(&"in_run"))
	assert_true(world.has_flag(&"in_profile"))
	world.clear_flag(&"in_run")
	assert_false(world.has_flag(&"in_run"))
	world.set_var(&"zero", 0)
	assert_false(world.has_flag(&"zero"), "a zero variable is not a set flag")
	world.set_var(&"two", 2)
	assert_true(world.has_flag(&"two"))


func test_run_variable_wins_over_profile_variable() -> void:
	world.set_var(&"trust", 5, WorldState.Scope.PROFILE)
	assert_almost(world.var_value(&"trust"), 5.0)
	world.set_var(&"trust", 1)
	assert_almost(world.var_value(&"trust"), 1.0)


func test_run_variable_wins_over_profile_flag() -> void:
	world.set_flag(&"cursed", WorldState.Scope.PROFILE)
	assert_true(world.has_flag(&"cursed"))
	world.set_var(&"cursed", false)
	assert_false(world.has_flag(&"cursed"), "a run value of false hides the profile flag, as var_value does")
	assert_almost(world.var_value(&"cursed"), 0.0)
	world.clear_flag(&"cursed")
	assert_true(world.has_flag(&"cursed"), "with the run value gone the profile decides again")


func test_choices_any_option_or_a_specific_one() -> void:
	assert_false(world.choice_made(&"door"))
	assert_true(world.record_choice(&"door", &"left"))
	assert_true(world.choice_made(&"door"))
	assert_true(world.choice_made(&"door", &"left"))
	assert_false(world.choice_made(&"door", &"right"))
	world.record_choice(&"vow", &"keep", WorldState.Scope.PROFILE)
	assert_true(world.choice_made(&"vow", &"keep"), "profile choices count too")
	assert_false(world.record_choice(&"", &"x"))
	assert_false(world.record_choice(&"door", &""))


func test_codex_and_pair_key() -> void:
	var key: StringName = WorldState.pair_key(&"duelist", &"giant")
	assert_eq(key, &"pair:duelist>giant")
	assert_false(world.codex_seen(key))
	assert_true(world.mark_codex_seen(key))
	assert_true(world.codex_seen(key))
	assert_false(world.codex_seen(WorldState.pair_key(&"giant", &"duelist")), "pairs are one way")
	assert_false(world.mark_codex_seen(&""))


func test_using_a_device_also_finds_it() -> void:
	assert_false(world.device_found(&"lever"))
	world.mark_device_found(&"lever")
	assert_true(world.device_found(&"lever"))
	assert_false(world.device_used(&"lever"))
	world.mark_device_used(&"crate")
	assert_true(world.device_used(&"crate"))
	assert_true(world.device_found(&"crate"))
	assert_false(world.mark_device_found(&""))


func test_victory_defeats_and_outcomes() -> void:
	world.start_run(13, 2)
	world.begin_boss(&"giant")
	assert_eq(world.current_boss, &"giant")
	world.finish_boss(&"giant", &"defeat", false)
	assert_false(world.is_defeated(&"giant"), "a loss is another attempt (D-46)")
	assert_eq(world.outcome_of(&"giant"), &"defeat")
	assert_eq(world.current_boss, &"", "the fight is over")
	world.begin_boss(&"giant")
	world.finish_boss(&"giant", &"victory", true)
	world.finish_boss(&"giant", &"victory", true)
	assert_eq(world.defeated, [&"giant"] as Array[StringName], "listed once")
	assert_eq(world.outcome_of(&"giant"), &"victory", "the latest outcome counts")
	assert_eq(world.last_outcome, &"victory")
	assert_eq(world.last_defeated(), &"giant")
	assert_eq(world.outcome_of(&"never_fought"), &"")
	world.finish_boss(&"", &"victory", true)
	assert_eq(world.defeated.size(), 1, "an empty boss id is ignored")


func test_progress_follows_defeated_over_length() -> void:
	assert_almost(world.progress(), 0.0, 0.0001, "no run, no progress")
	world.start_run(4, 1)
	world.finish_boss(&"a", &"victory", true)
	assert_almost(world.progress(), 0.25)
	world.finish_boss(&"b", &"victory", true)
	world.finish_boss(&"c", &"victory", true)
	world.finish_boss(&"d", &"victory", true)
	world.finish_boss(&"e", &"victory", true)
	assert_almost(world.progress(), 1.0, 0.0001, "never above 1")


func test_shared_tags_are_the_overlap_without_repeats() -> void:
	world.set_boss_tags(&"a", PackedStringArray(["water", "mirror", "water"]))
	world.set_boss_tags(&"b", PackedStringArray(["mirror", "water", "bell"]))
	var shared: PackedStringArray = world.shared_tags(&"a", &"b")
	assert_eq(shared.size(), 2)
	assert_true(shared.has("water") and shared.has("mirror"))
	assert_eq(world.shared_tags(&"a", &"unknown").size(), 0)
	assert_eq(world.boss_tags(&"unknown").size(), 0)


func test_start_run_clears_run_facts_and_keeps_profile_facts() -> void:
	world.set_var(&"kills", 4)
	world.set_var(&"legacy", 9, WorldState.Scope.PROFILE)
	world.record_choice(&"door", &"left")
	world.mark_device_used(&"lever")
	world.mark_codex_seen(&"story_1")
	world.finish_boss(&"a", &"victory", true)
	world.start_run(17, 3)
	assert_false(world.has_var(&"kills"))
	assert_false(world.choice_made(&"door"))
	assert_false(world.device_found(&"lever"))
	assert_true(world.defeated.is_empty())
	assert_eq(world.last_outcome, &"")
	assert_eq(world.run_length, 17)
	assert_eq(world.playthrough, 3)
	assert_almost(world.var_value(&"legacy"), 9.0)
	assert_true(world.codex_seen(&"story_1"))


func test_run_state_survives_a_json_round_trip() -> void:
	world.start_run(23, 2)
	world.set_var(&"kills", 7)
	world.set_var(&"fear", 0.25)
	world.set_flag(&"seen_door")
	world.record_choice(&"door", &"left")
	world.mark_device_found(&"lever")
	world.mark_device_used(&"crate")
	world.begin_boss(&"giant")
	world.finish_boss(&"duelist", &"victory", true)
	var text: String = JSON.stringify(world.run_to_dict())
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary)
	var back: WorldState = WorldState.new()
	back.load_run_dict(parsed as Dictionary)
	assert_eq(back.run_vars[&"kills"], 7)
	assert_true(typeof(back.run_vars[&"kills"]) == TYPE_INT, "whole numbers come back as ints")
	assert_almost(back.var_value(&"fear"), 0.25)
	assert_true(back.has_flag(&"seen_door"))
	assert_true(back.choice_made(&"door", &"left"))
	assert_true(back.device_found(&"lever") and back.device_used(&"crate"))
	assert_eq(back.current_boss, &"giant")
	assert_eq(back.defeated, [&"duelist"] as Array[StringName])
	assert_eq(back.outcome_of(&"duelist"), &"victory")
	assert_eq(back.last_outcome, &"victory")
	assert_eq(back.run_length, 23)
	assert_eq(back.playthrough, 2)


func test_profile_state_survives_a_json_round_trip() -> void:
	world.set_var(&"legacy", 3, WorldState.Scope.PROFILE)
	world.set_flag(&"met_him", WorldState.Scope.PROFILE)
	world.record_choice(&"vow", &"keep", WorldState.Scope.PROFILE)
	world.mark_codex_seen(&"story_1")
	var parsed: Variant = JSON.parse_string(JSON.stringify(world.profile_to_dict()))
	var back: WorldState = WorldState.new()
	back.load_profile_dict(parsed as Dictionary)
	assert_almost(back.var_value(&"legacy"), 3.0)
	assert_true(back.has_flag(&"met_him"))
	assert_true(back.choice_made(&"vow", &"keep"))
	assert_true(back.codex_seen(&"story_1"))


func test_loading_bad_data_gives_an_empty_state_not_an_error() -> void:
	var back: WorldState = WorldState.new()
	back.load_run_dict({"vars": 5, "defeated": "x", "playthrough": "two", "run_length": -4, "choices": [1]})
	assert_true(back.run_vars.is_empty())
	assert_true(back.defeated.is_empty())
	assert_eq(back.playthrough, 1)
	assert_eq(back.run_length, 0)
	back.load_run_dict({"vars": {"ok": 1, "text": "no", "": 3}, "defeated": ["a", "a", ""]})
	assert_eq(back.run_vars.size(), 1, "only the valid variable loads")
	assert_eq(back.defeated, [&"a"] as Array[StringName], "duplicates and empty ids are dropped")
	back.load_profile_dict({})
	assert_true(back.codex.is_empty())
