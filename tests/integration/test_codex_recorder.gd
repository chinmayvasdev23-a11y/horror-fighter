extends TestCase
# S5.9: the recorder node writes the codex from the EventBus, once per frame
# and again as it leaves the tree.

var _store: SaveStore = null
var _dir: String = ""
var _recorder: CodexRecorder = null


func before_each() -> void:
	_dir = "user://test_codex_recorder_%d" % Time.get_ticks_usec()
	_store = SaveStore.new(_dir)
	_recorder = CodexRecorder.new()
	_recorder.codex = Codex.new(_store)
	(Engine.get_main_loop() as SceneTree).root.add_child(_recorder)


func after_each() -> void:
	_remove_recorder()
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)


func _remove_recorder() -> void:
	if _recorder != null:
		_recorder.get_parent().remove_child(_recorder)
		_recorder.queue_free()
		_recorder = null


func _saved() -> Codex:
	var other: Codex = Codex.new(_store)
	other.load_profile()
	return other


func _frames() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	await tree.process_frame
	await tree.process_frame


func test_the_recorder_loads_the_profile_on_entering() -> void:
	assert_true(_recorder.codex.is_loaded())


func test_story_events_are_recorded_and_saved_at_the_end_of_the_frame() -> void:
	EventBus.run_started.emit(1, 13)
	EventBus.transition_started.emit(&"", &"giant")
	EventBus.transition_started.emit(&"giant", &"duelist")
	EventBus.storylet_played.emit(&"bridge_1")
	EventBus.choice_made.emit(&"mercy", &"spare")
	EventBus.post(&"ending_reached", {"ending_id": &"dawn"})
	EventBus.post(&"part_broken", {"part_id": &"arm"})
	# A storylet effect applied after the event still reaches the same save.
	_recorder.codex.world.set_var(&"seen_bridges", 1, WorldState.Scope.PROFILE)
	assert_false(_store.exists("profile"), "not written inside the event")
	await _frames()
	var saved: Codex = _saved()
	assert_eq(saved.pairs_seen(), [PackedStringArray(["giant", "duelist"])])
	assert_eq(saved.storylets_seen(), [&"bridge_1"])
	assert_eq(saved.choices_made(), {&"mercy": [&"spare"]})
	assert_eq(saved.endings_reached(), [&"dawn"])
	assert_eq(saved.world.var_value(&"seen_bridges"), 1.0)
	assert_eq(saved.history.size(), 1)
	assert_eq(saved.history[0]["entries"], ["pair:giant>duelist", "storylet:bridge_1", "choice:mercy=spare", "ending:dawn"])


func test_run_end_closes_the_history_entry() -> void:
	EventBus.run_started.emit(2, 17)
	EventBus.run_ended.emit(RunPlan.OUTCOME_COMPLETE)
	await _frames()
	assert_eq(_saved().history, [{"playthrough": 2, "length": 17, "entries": [], "outcome": "complete"}])


func test_leaving_the_tree_writes_at_once_and_stops_listening() -> void:
	EventBus.storylet_played.emit(&"last_words")
	var codex: Codex = _recorder.codex
	_remove_recorder()
	assert_eq(_saved().storylets_seen(), [&"last_words"], "no frame has passed")
	EventBus.storylet_played.emit(&"after")
	assert_eq(codex.storylets_seen(), [&"last_words"])


func test_nothing_to_record_writes_no_file() -> void:
	EventBus.transition_started.emit(&"", &"giant")
	EventBus.storylet_played.emit(&"")
	EventBus.post(&"ending_reached", {})
	await _frames()
	assert_false(_store.exists("profile"))
