extends TestCase
# S5.10: whole runs through RunFlow, headless: every length, the order of the
# steps, defeat, saving and resuming, and the ending.

var store: SaveStore
var dir: String = ""
var recorder: CodexRecorder = null
var endings: Array[StringName] = []


func before_each() -> void:
	dir = "user://test_run_flow_%d" % Time.get_ticks_usec()
	store = SaveStore.new(dir)
	endings = []
	EventBus.game_event.connect(_on_game_event)


func after_each() -> void:
	EventBus.game_event.disconnect(_on_game_event)
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)


func _on_game_event(event_name: StringName, data: Dictionary) -> void:
	if event_name == RunFlow.EVENT_ENDING_REACHED:
		endings.append(StringName(str(data.get("ending_id", ""))))


func _flow() -> RunFlow:
	var codex: Codex = Codex.new(store)
	codex.load_profile()
	var director: TransitionDirector = TransitionDirector.new(PlaceholderStory.storylets(), PlaceholderStory.templates())
	PlaceholderRoster.register(codex.world, director)
	return RunFlow.new(RunSession.new(store), codex, director, PlaceholderRoster.ids())


# Plays every beat of `beats` and returns their ids.
func _play(flow: RunFlow, beats: Array[RunBeat]) -> Array[String]:
	var out: Array[String] = []
	for beat: RunBeat in beats:
		assert_not_null(beat.sequence)
		flow.beat_played(beat)
		out.append(String(beat.storylet.id if beat.storylet != null else beat.template.id))
	return out


# Everything up to the next fight; returns the ids of the beats played.
func _to_fight(flow: RunFlow) -> Array[String]:
	var seen: Array[String] = []
	if flow.step() == RunFlow.Step.AFTERMATH:
		seen.append_array(_play(flow, flow.aftermath()))
		flow.finish_aftermath()
	if flow.step() == RunFlow.Step.CHOOSE:
		var offered: Array[BossCandidate] = flow.candidates()
		assert_not_empty(offered)
		assert_true(flow.choose(offered[0].boss_id))
	if flow.step() == RunFlow.Step.APPROACH:
		seen.append_array(_play(flow, flow.approach()))
		flow.finish_approach()
	return seen


func _win(flow: RunFlow) -> void:
	assert_eq(flow.begin_fight(), flow.session.plan.attempts_at(flow.next_boss))
	assert_true(flow.finish_fight(Encounter.OUTCOME_VICTORY))


func test_a_run_of_each_length_plays_to_its_ending() -> void:
	for length: int in RunConfig.new().lengths:
		endings = []
		var flow: RunFlow = _flow()
		assert_true(flow.start(length, 4000 + length))
		var fought: Dictionary = {}
		var seen: Array[String] = []
		for n: int in length:
			seen.append_array(_to_fight(flow))
			assert_eq(flow.step(), RunFlow.Step.FIGHT, "length %d, fight %d" % [length, n + 1])
			assert_false(fought.has(flow.next_boss), "no boss twice")
			fought[flow.next_boss] = true
			_win(flow)
		assert_eq(fought.size(), length)
		assert_eq(flow.step(), RunFlow.Step.ENDING)
		assert_false(store.exists(RunFlow.SLOT), "a finished run keeps no story save")
		assert_false(flow.has_saved_run())
		var beats: Array[RunBeat] = flow.ending()
		var last: Array[String] = _play(flow, beats)
		flow.finish_ending(beats)
		assert_eq(flow.step(), RunFlow.Step.DONE)
		assert_eq(last.size(), 2, "the last resolution and an ending")
		assert_eq(endings.size(), 1)
		assert_eq(seen.count(String(PlaceholderStory.OPENING)), 1)
		assert_eq(seen.count(String(PlaceholderStory.MIDPOINT)), 1, "length %d" % length)
		assert_eq(_count_starting(seen, "resolution_"), length - 1)
		assert_eq(_count_starting(seen, "intro_"), length)
		assert_eq(_count_starting(seen, "motif_"), length - 1, "a bridge between each two")


func _count_starting(ids: Array[String], prefix: String) -> int:
	var out: int = 0
	for id: String in ids:
		if id.begins_with(prefix):
			out += 1
	return out


func test_the_first_fight_follows_the_opening_and_an_introduction() -> void:
	var flow: RunFlow = _flow()
	assert_true(flow.start(13, 5))
	assert_eq(flow.step(), RunFlow.Step.AFTERMATH)
	assert_false(flow.choose(&"stub_01"), "not yet")
	assert_eq(flow.begin_fight(), -1)
	var seen: Array[String] = _to_fight(flow)
	assert_eq(seen.size(), 2)
	assert_eq(seen[0], String(PlaceholderStory.OPENING))
	assert_true(seen[1].begins_with("intro_"))


func test_a_choice_outside_the_offer_is_refused() -> void:
	var flow: RunFlow = _flow()
	assert_true(flow.start(13, 5))
	flow.aftermath()
	flow.finish_aftermath()
	var offered: Array[StringName] = []
	for candidate: BossCandidate in flow.candidates():
		offered.append(candidate.boss_id)
		assert_ne(candidate.clue_tag, "")
	assert_eq(offered.size(), 3)
	for id: StringName in PlaceholderRoster.ids():
		if not offered.has(id):
			assert_false(flow.choose(id))
			break
	assert_eq(flow.step(), RunFlow.Step.CHOOSE)


func test_the_seed_decides_the_run() -> void:
	var first: Array = _three_fights(91)
	var second: Array = _three_fights(91)
	var other: Array = _three_fights(92)
	assert_eq(first, second)
	assert_ne(first, other)


func _three_fights(seed_value: int) -> Array:
	# A new profile each time: what the codex has seen also counts.
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
	var flow: RunFlow = _flow()
	flow.start(13, seed_value)
	var out: Array = []
	for n: int in 3:
		out.append(_to_fight(flow))
		out.append(flow.next_boss)
		_win(flow)
	return out


func test_a_defeat_comes_back_to_the_same_fight() -> void:
	var flow: RunFlow = _flow()
	assert_true(flow.start(13, 5))
	_to_fight(flow)
	var boss: StringName = flow.next_boss
	assert_eq(flow.begin_fight(), 0)
	assert_true(flow.finish_fight(Encounter.OUTCOME_DEFEAT))
	assert_eq(flow.step(), RunFlow.Step.FIGHT)
	assert_eq(flow.next_boss, boss)
	assert_eq(flow.begin_fight(), 1)


func test_a_saved_run_resumes_where_it_was() -> void:
	var flow: RunFlow = _flow()
	assert_true(flow.start(17, 12))
	_to_fight(flow)
	_win(flow)
	flow.world().set_flag(&"seen_the_portrait")
	_play(flow, flow.aftermath())
	flow.finish_aftermath()
	var offered: Array[StringName] = []
	for candidate: BossCandidate in flow.candidates():
		offered.append(candidate.boss_id)

	var again: RunFlow = _flow()
	assert_true(again.has_saved_run())
	assert_true(again.resume())
	assert_eq(again.step(), RunFlow.Step.CHOOSE)
	var after: Array[StringName] = []
	for candidate: BossCandidate in again.candidates():
		after.append(candidate.boss_id)
	assert_eq(after, offered, "the same choices")
	assert_true(again.world().has_flag(&"seen_the_portrait"))
	assert_true(again.choose(after[1]))

	var third: RunFlow = _flow()
	assert_true(third.resume())
	assert_eq(third.step(), RunFlow.Step.APPROACH)
	assert_eq(third.next_boss, after[1])


func test_leaving_mid_fight_resumes_that_fight_as_a_retry() -> void:
	var flow: RunFlow = _flow()
	assert_true(flow.start(13, 5))
	_to_fight(flow)
	var boss: StringName = flow.next_boss
	assert_eq(flow.begin_fight(), 0)
	var again: RunFlow = _flow()
	assert_true(again.resume())
	assert_eq(again.step(), RunFlow.Step.FIGHT)
	assert_eq(again.next_boss, boss)
	assert_eq(again.begin_fight(), 1)


func test_a_lost_story_save_keeps_the_run() -> void:
	var flow: RunFlow = _flow()
	assert_true(flow.start(13, 5))
	_to_fight(flow)
	_win(flow)
	var boss: StringName = flow.session.plan.defeated[0]
	store.delete(RunFlow.SLOT)
	var again: RunFlow = _flow()
	assert_true(again.resume())
	assert_eq(again.session.boss_index(), 1)
	assert_eq(again.world().last_defeated(), boss)
	assert_eq(again.step(), RunFlow.Step.AFTERMATH)
	var seen: Array[String] = _to_fight(again)
	assert_true(seen[0].begins_with("resolution_"))
	assert_ne(again.next_boss, boss)


func test_a_story_save_of_another_run_is_ignored() -> void:
	var flow: RunFlow = _flow()
	assert_true(flow.start(13, 5))
	_to_fight(flow)
	var other: RunSession = RunSession.new(store)
	assert_true(other.start_run(13, 6))
	var again: RunFlow = _flow()
	assert_true(again.resume())
	assert_eq(again.next_boss, &"")
	assert_eq(again.step(), RunFlow.Step.AFTERMATH)


func test_abandoning_deletes_both_saves() -> void:
	var flow: RunFlow = _flow()
	assert_true(flow.start(13, 5))
	flow.abandon()
	assert_false(store.exists(RunFlow.SLOT))
	assert_false(flow.has_saved_run())
	assert_eq(flow.step(), RunFlow.Step.DONE)


func test_a_refused_length_starts_nothing() -> void:
	var flow: RunFlow = _flow()
	assert_false(flow.start(14, 5))
	assert_false(flow.has_saved_run())
	assert_eq(flow.step(), RunFlow.Step.DONE)
