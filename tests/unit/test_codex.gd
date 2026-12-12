extends TestCase
# S5.9: what the codex records, how it is queried, and how it shares the
# profile save.

const STORYLET_SCRIPT: String = "res://src/narrative/storylet.gd"

var store: SaveStore
var codex: Codex
var dir: String = ""


func before_each() -> void:
	dir = "user://test_codex_%d" % Time.get_ticks_usec()
	store = SaveStore.new(dir)
	codex = Codex.new(store)
	codex.load_profile()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)


func _reloaded() -> Codex:
	var other: Codex = Codex.new(store)
	other.load_profile()
	return other


func _profile() -> Dictionary:
	var result: Dictionary = store.read("profile", "profile")
	if not result["ok"]:
		return {}
	var data: Dictionary = result["data"]
	return data


func test_a_missing_profile_loads_empty_and_writes_nothing() -> void:
	assert_true(codex.is_loaded())
	assert_empty(codex.storylets_seen())
	assert_empty(codex.pairs_seen())
	assert_empty(codex.choices_made())
	assert_empty(codex.endings_reached())
	assert_empty(codex.history)
	assert_false(store.exists("profile"), "loading alone writes no file")


func test_everything_recorded_survives_a_reload() -> void:
	assert_true(codex.record_storylet(&"intro_a"))
	assert_true(codex.record_pair(&"giant", &"duelist"))
	assert_true(codex.record_choice(&"mercy", &"spare"))
	assert_true(codex.record_ending(&"dawn"))
	assert_true(codex.save_profile())
	var again: Codex = _reloaded()
	assert_eq(again.storylets_seen(), [&"intro_a"])
	assert_eq(again.pairs_seen(), [PackedStringArray(["giant", "duelist"])])
	assert_eq(again.choices_made(), {&"mercy": [&"spare"]})
	assert_eq(again.endings_reached(), [&"dawn"])


func test_predicates_read_the_codex_after_a_new_run() -> void:
	codex.record_pair(&"giant", &"duelist")
	codex.record_choice(&"mercy", &"spare")
	codex.save_profile()
	var again: Codex = _reloaded()
	again.world.start_run(13, 2)
	assert_true(Predicate.codex_seen(WorldState.pair_key(&"giant", &"duelist")).evaluate(again.world))
	assert_false(Predicate.codex_seen(WorldState.pair_key(&"duelist", &"giant")).evaluate(again.world), "pairs are directed")
	assert_true(Predicate.codex_seen(Codex.choice_key(&"mercy", &"spare")).evaluate(again.world))
	assert_false(Predicate.choice_made(&"mercy").evaluate(again.world), "this run has not chosen")


func test_every_option_taken_is_kept_once() -> void:
	codex.record_choice(&"mercy", &"spare")
	codex.record_choice(&"mercy", &"strike")
	codex.record_choice(&"mercy", &"spare")
	codex.record_choice(&"door", &"left")
	var made: Dictionary = codex.choices_made()
	assert_eq(made[&"mercy"], [&"spare", &"strike"])
	assert_eq(made[&"door"], [&"left"])


func test_lists_are_sorted_by_name() -> void:
	for id: StringName in [&"zulu", &"alpha", &"mike"]:
		codex.record_storylet(id)
	assert_eq(codex.storylets_seen(), [&"alpha", &"mike", &"zulu"])


func test_bad_ids_record_nothing() -> void:
	var long_id: StringName = StringName("x".repeat(WorldState.MAX_NAME_LENGTH))
	assert_false(codex.record_storylet(&""))
	assert_false(codex.record_storylet(long_id), "key over the length limit")
	assert_false(codex.record_pair(&"", &"duelist"))
	assert_false(codex.record_pair(&"giant", &""))
	assert_false(codex.record_pair(&"a>b", &"c"))
	assert_false(codex.record_choice(&"", &"spare"))
	assert_false(codex.record_choice(&"mercy", &""))
	assert_false(codex.record_choice(&"a=b", &"c"))
	assert_false(codex.record_ending(&""))
	assert_empty(codex.world.codex)


func test_history_keeps_each_run_in_the_order_seen() -> void:
	codex.begin_run(1, 13)
	codex.record_storylet(&"b")
	codex.record_storylet(&"a")
	codex.record_storylet(&"b")
	codex.end_run(RunPlan.OUTCOME_COMPLETE)
	codex.record_storylet(&"between_runs")
	codex.begin_run(2, 17)
	codex.record_storylet(&"a")
	codex.save_profile()
	var runs: Array[Dictionary] = _reloaded().history
	assert_eq(runs.size(), 2)
	assert_eq(runs[0], {"playthrough": 1, "length": 13, "entries": ["storylet:b", "storylet:a"], "outcome": "complete"})
	assert_eq(runs[1], {"playthrough": 2, "length": 17, "entries": ["storylet:a"], "outcome": ""})
	assert_true(runs[0]["playthrough"] is int, "not the float JSON stores")


func test_a_resumed_run_goes_on_and_a_replaced_one_is_abandoned() -> void:
	codex.begin_run(1, 13)
	codex.record_ending(&"one")
	codex.save_profile()
	var again: Codex = _reloaded()
	again.record_ending(&"two")
	assert_eq(again.history.size(), 1)
	assert_eq(again.history[0]["entries"], ["ending:one", "ending:two"])
	again.begin_run(1, 17)
	assert_eq(again.history[0]["outcome"], "abandoned")
	assert_eq(again.history[1]["outcome"], "")


# S5.10: the ending plays after run_ended has closed the run.
func test_the_ending_of_a_completed_run_stays_in_its_history() -> void:
	codex.begin_run(1, 13)
	codex.record_storylet(&"a")
	codex.end_run(RunPlan.OUTCOME_COMPLETE)
	assert_true(codex.record_ending(&"first"))
	codex.save_profile()
	var runs: Array[Dictionary] = _reloaded().history
	assert_eq(runs[0]["entries"], ["storylet:a", "ending:first"])
	codex.record_storylet(&"b")
	assert_eq(codex.history[0]["entries"], ["storylet:a", "ending:first"], "only the ending")
	codex.begin_run(2, 13)
	codex.end_run(RunPlan.OUTCOME_ABANDONED)
	codex.record_ending(&"second")
	assert_eq(codex.history[1]["entries"], [], "an abandoned run takes no more")


func test_history_is_capped_but_the_keys_stay() -> void:
	for i: int in Codex.MAX_HISTORY + 3:
		codex.begin_run(i + 1, 13)
		codex.record_storylet(StringName("s%d" % i))
	assert_eq(codex.history.size(), Codex.MAX_HISTORY)
	assert_eq(codex.history[0]["playthrough"], 4)
	assert_eq(codex.storylets_seen().size(), Codex.MAX_HISTORY + 3)


func test_saving_keeps_the_rest_of_the_profile() -> void:
	store.write("profile", "profile", {"playthroughs": 3, "achievements": ["a"]})
	codex.load_profile()
	codex.record_storylet(&"x")
	# Another system writes the profile after the codex has loaded it.
	var other: Dictionary = _profile()
	other["playthroughs"] = 4
	store.write("profile", "profile", other)
	assert_true(codex.save_profile())
	var data: Dictionary = _profile()
	assert_eq(int(data["playthroughs"]), 4)
	assert_eq(data["achievements"], ["a"])
	assert_has(data["story"]["codex"], "storylet:x")


func test_a_finished_run_counts_without_losing_the_codex() -> void:
	codex.record_storylet(&"x")
	codex.save_profile()
	var session: RunSession = RunSession.new(store)
	session.start_run(13, 5)
	for i: int in 13:
		var boss: StringName = StringName("boss%d" % i)
		session.begin_encounter(boss)
		session.finish_encounter(boss, Encounter.OUTCOME_VICTORY)
	assert_eq(int(_profile()["playthroughs"]), 1)
	assert_eq(_reloaded().storylets_seen(), [&"x"])


func test_profile_variables_are_saved_with_the_codex() -> void:
	codex.world.set_var(&"deaths", 7, WorldState.Scope.PROFILE)
	codex.world.set_flag(&"this_run_only")
	codex.save_profile()
	var again: Codex = _reloaded()
	assert_eq(again.world.var_value(&"deaths"), 7.0)
	assert_false(again.world.has_flag(&"this_run_only"))


func test_an_unreadable_profile_is_left_alone() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var path: String = store.path_for("profile")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	var broken: Codex = Codex.new(store)
	assert_false(broken.load_profile())
	assert_false(broken.is_loaded())
	assert_true(broken.record_storylet(&"x"), "still recorded in memory")
	assert_false(broken.save_profile())
	assert_eq(FileAccess.get_file_as_string(path), "{ not json")


func test_saving_before_loading_is_refused() -> void:
	codex.record_storylet(&"kept")
	codex.save_profile()
	var unloaded: Codex = Codex.new(store)
	unloaded.record_storylet(&"new")
	assert_false(unloaded.save_profile())
	assert_eq(_reloaded().storylets_seen(), [&"kept"])


func test_damaged_entries_are_dropped() -> void:
	store.write("profile", "profile", {
		"story": "nonsense",
		"story_history": [5, {"playthrough": 2}, {"entries": "x"}, {"playthrough": "no", "entries": ["ending:a", "ending:a", ""]}],
	})
	assert_true(codex.load_profile())
	assert_empty(codex.world.codex)
	assert_eq(codex.history, [{"playthrough": 1, "length": 0, "entries": ["ending:a"], "outcome": ""}])
	store.write("profile", "profile", {"story_history": "nonsense"})
	codex.load_profile()
	assert_empty(codex.history)


func test_the_storylet_key_matches_the_storylet_class() -> void:
	# Storylet.mark_shown() writes the key itself (S5.3). Until that class is in
	# the project there is nothing to compare with.
	var prefix: String = Codex.STORYLET_PREFIX
	if ResourceLoader.exists(STORYLET_SCRIPT):
		var script: Script = load(STORYLET_SCRIPT)
		prefix = str(script.get_script_constant_map().get("SEEN_PREFIX", ""))
	assert_eq(prefix, Codex.STORYLET_PREFIX)
