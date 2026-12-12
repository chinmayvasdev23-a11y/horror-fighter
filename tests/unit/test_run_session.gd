extends TestCase

var service: RunSession
var store: SaveStore
var dir: String = ""
var events: Array = []
var bus_events: Array = []


func before_each() -> void:
	dir = "user://test_run_%d" % Time.get_ticks_usec()
	store = SaveStore.new(dir)
	service = _make_service()
	events = []


func after_each() -> void:
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)


func _make_service() -> RunSession:
	var session: RunSession = RunSession.new(store)
	session.started.connect(_on_started)
	session.boss_defeated.connect(_on_defeated)
	session.ended.connect(_on_ended)
	return session


func _on_started(playthrough: int, length: int) -> void:
	events.append(["started", playthrough, length])


func _on_defeated(boss_id: StringName, order_index: int) -> void:
	events.append(["defeated", boss_id, order_index])


func _on_ended(outcome: StringName) -> void:
	events.append(["ended", outcome])


func _profile() -> Dictionary:
	var result: Dictionary = store.read(RunSession.SLOT_PROFILE, RunSession.SLOT_PROFILE)
	if not result["ok"]:
		return {}
	var data: Dictionary = result["data"]
	return data


func _win(id: StringName) -> void:
	service.begin_encounter(id)
	service.finish_encounter(id, Encounter.OUTCOME_VICTORY)


func test_no_run_before_start() -> void:
	assert_false(service.is_running())
	assert_eq(service.boss_index(), 0)
	assert_eq(service.begin_encounter(&"a"), -1)
	assert_false(service.finish_encounter(&"a", Encounter.OUTCOME_VICTORY))
	assert_false(service.end_run())


func test_start_uses_default_length_and_announces() -> void:
	assert_true(service.start_run(-1, 77))
	assert_true(service.is_running())
	assert_eq(service.plan.length, 13)
	assert_eq(service.plan.run_seed, 77)
	assert_eq(service.plan.playthrough, 1)
	assert_eq(events, [["started", 1, 13]])
	assert_true(store.exists(RunSession.SLOT_RUN))


func test_start_rejects_bad_length_and_seed() -> void:
	assert_false(service.start_run(14, 5))
	assert_false(service.start_run(13, RunPlan.MAX_SEED + 1))
	assert_false(service.is_running())
	assert_empty(events)
	assert_false(store.exists(RunSession.SLOT_RUN))


func test_random_seed_is_in_range() -> void:
	assert_true(service.start_run(17))
	assert_between(float(service.plan.run_seed), 0.0, float(RunPlan.MAX_SEED))
	assert_eq(service.plan.length, 17)


func test_fight_flow_and_events() -> void:
	service.start_run(13, 5)
	assert_eq(service.begin_encounter(&"duelist"), 0)
	assert_true(service.finish_encounter(&"duelist", Encounter.OUTCOME_VICTORY))
	assert_eq(service.boss_index(), 1)
	assert_eq(events[1], ["defeated", &"duelist", 0])
	_win(&"giant")
	assert_eq(events[2], ["defeated", &"giant", 1])


func test_encounter_seed_follows_the_attempt() -> void:
	service.start_run(13, 4242)
	var attempt0: int = service.begin_encounter(&"giant")
	var seed0: int = service.encounter_seed(&"giant")
	assert_eq(seed0, Encounter.derive_seed(4242, &"giant", attempt0))
	service.finish_encounter(&"giant", Encounter.OUTCOME_DEFEAT)
	service.begin_encounter(&"giant")
	assert_ne(service.encounter_seed(&"giant"), seed0, "a retry gets its own seed")
	var other: RunSession = _make_service()
	other.start_run(13, 4242)
	other.begin_encounter(&"giant")
	assert_eq(other.encounter_seed(&"giant"), seed0, "same run, boss and attempt: same seed")


func test_defeat_keeps_the_run_going() -> void:
	service.start_run(13, 5)
	service.begin_encounter(&"a")
	service.finish_encounter(&"a", Encounter.OUTCOME_DEFEAT)
	assert_true(service.is_running())
	assert_eq(service.boss_index(), 0)
	assert_eq(events.size(), 1, "only run_started so far")


func test_resume_restores_the_saved_run() -> void:
	service.start_run(23, 31337)
	_win(&"a")
	service.begin_encounter(&"b")
	service.finish_encounter(&"b", Encounter.OUTCOME_DEFEAT)
	service.begin_encounter(&"b")
	var fresh: RunSession = _make_service()
	assert_true(fresh.has_saved_run())
	events.clear()
	assert_true(fresh.resume())
	assert_empty(events, "resuming does not announce a new run")
	assert_eq(fresh.plan.length, 23)
	assert_eq(fresh.plan.run_seed, 31337)
	assert_eq(fresh.boss_index(), 1)
	assert_eq(fresh.plan.attempts_at(&"b"), 1)
	assert_eq(fresh.plan.current_boss, &"b")
	assert_true(fresh.is_running())


func test_resume_without_a_save_does_nothing() -> void:
	assert_false(service.has_saved_run())
	assert_false(service.resume())
	assert_false(service.is_running())


func test_damaged_save_is_ignored() -> void:
	store.write(RunSession.SLOT_RUN, RunSession.SLOT_RUN, {"length": 14, "seed": 1, "defeated": []})
	assert_false(service.has_saved_run())
	assert_false(service.resume())


func test_abandoning_ends_the_run_and_removes_the_save() -> void:
	service.start_run(13, 5)
	_win(&"a")
	events.clear()
	assert_true(service.end_run())
	assert_false(service.is_running())
	assert_eq(service.plan.outcome, RunPlan.OUTCOME_ABANDONED)
	assert_eq(events, [["ended", RunPlan.OUTCOME_ABANDONED]])
	assert_false(store.exists(RunSession.SLOT_RUN))
	assert_false(service.end_run(), "a run ends once")
	var profile: Dictionary = _profile()
	assert_false(profile.has(RunSession.PROFILE_PLAYTHROUGHS), "an abandoned run is not a finished playthrough")


func test_last_victory_completes_and_counts_a_playthrough() -> void:
	service.start_run(13, 5)
	for i: int in 13:
		_win(StringName("boss_%d" % i))
	assert_false(service.is_running())
	assert_eq(service.plan.outcome, RunPlan.OUTCOME_COMPLETE)
	assert_eq(events.back(), ["ended", RunPlan.OUTCOME_COMPLETE])
	assert_eq(events[events.size() - 2], ["defeated", &"boss_12", 12], "the last boss is announced before the end")
	assert_false(store.exists(RunSession.SLOT_RUN))
	var profile: Dictionary = _profile()
	assert_eq(int(profile[RunSession.PROFILE_PLAYTHROUGHS]), 1)
	events.clear()
	service.start_run(13, 6)
	assert_eq(service.plan.playthrough, 2, "the next run is the second playthrough")
	assert_eq(events, [["started", 2, 13]])


func test_new_run_replaces_the_saved_one() -> void:
	service.start_run(13, 1)
	_win(&"a")
	service.start_run(17, 2)
	var fresh: RunSession = _make_service()
	assert_true(fresh.resume())
	assert_eq(fresh.plan.length, 17)
	assert_eq(fresh.boss_index(), 0)


func test_profile_keys_of_other_systems_survive() -> void:
	store.write(RunSession.SLOT_PROFILE, RunSession.SLOT_PROFILE, {"codex": {"seen": ["x"]}})
	service.start_run(13, 5)
	for i: int in 13:
		_win(StringName("boss_%d" % i))
	var profile: Dictionary = _profile()
	assert_true(profile.has("codex"))
	assert_eq(int(profile[RunSession.PROFILE_PLAYTHROUGHS]), 1)


func test_autoload_forwards_the_signals_to_the_event_bus() -> void:
	var script: GDScript = load("res://src/run/run_service.gd")
	var wrapper: Node = script.new()
	wrapper.call("use_session", service)
	EventBus.run_started.connect(_on_bus_started)
	EventBus.boss_defeated.connect(_on_bus_defeated)
	EventBus.run_ended.connect(_on_bus_ended)
	service.start_run(13, 9)
	_win(&"a")
	service.end_run()
	EventBus.run_started.disconnect(_on_bus_started)
	EventBus.boss_defeated.disconnect(_on_bus_defeated)
	EventBus.run_ended.disconnect(_on_bus_ended)
	wrapper.free()
	assert_eq(bus_events, [["started", 1, 13], ["defeated", &"a", 0], ["ended", RunPlan.OUTCOME_ABANDONED]])


func _on_bus_started(playthrough: int, length: int) -> void:
	bus_events.append(["started", playthrough, length])


func _on_bus_defeated(boss_id: StringName, order_index: int) -> void:
	bus_events.append(["defeated", boss_id, order_index])


func _on_bus_ended(outcome: StringName) -> void:
	bus_events.append(["ended", outcome])
