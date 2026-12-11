extends TestCase
# MusicPlayer on real AudioStreamSynchronized playback (S4.4): the layers are
# built and started together, their levels follow the director's intensity
# parameter, the section state changes the section on a bar line, the music
# loops, and it stops.

var _tree: SceneTree
var _host: Node
var _core: AudioDirectorCore
var _player: MusicPlayer


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_host = Node.new()
	_tree.root.add_child(_host)
	_core = AudioDirectorCore.new(NullAudioBackend.new())
	_player = null


func after_each() -> void:
	_tree.root.remove_child(_host)
	_host.queue_free()


func _wait(seconds: float) -> void:
	await _tree.create_timer(seconds).timeout


func _wav(seconds: float) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	var frames: int = int(seconds * 8000.0)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(frames * 2)
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frames
	return wav


func _layer(layer_id: StringName, seconds: float, from: float, full: float) -> MusicLayerDefinition:
	var l: MusicLayerDefinition = MusicLayerDefinition.new()
	l.layer_id = layer_id
	l.stream = _wav(seconds)
	l.fade_in_start = from
	l.fade_in_end = full
	return l


func _section(section_id: StringName, seconds: float) -> MusicSectionDefinition:
	var s: MusicSectionDefinition = MusicSectionDefinition.new()
	s.section_id = section_id
	var list: Array[MusicLayerDefinition] = [
		_layer(&"base", seconds, 0.0, 0.0),
		_layer(&"mid", seconds, 0.3, 0.6),
		_layer(&"top", seconds, 0.8, 1.0),
	]
	s.layers = list
	return s


# bpm 120, 4 beats: a bar and the loop are 2 s by default; bpm 240 and 1 beat
# make them 0.25 s, for the test that waits for loops.
func _track(bpm: float = 120.0, beats: int = 4) -> MusicTrackDefinition:
	var t: MusicTrackDefinition = MusicTrackDefinition.new()
	t.track_id = &"t"
	t.bpm = bpm
	t.beats_per_bar = beats
	t.loop_bars = 1
	t.crossfade_seconds = 1.0
	t.intensity_rise_seconds = 1.0
	t.intensity_fall_seconds = 4.0
	var seconds: float = t.loop_seconds()
	t.sections = [_section(&"a", seconds), _section(&"b", seconds)]
	return t


func _made(definition: MusicTrackDefinition) -> MusicPlayer:
	_player = MusicPlayer.new()
	_player.params = _core
	_host.add_child(_player)
	assert_true(_player.setup(definition))
	return _player


func _db(section_id: StringName, layer_id: StringName) -> float:
	var sync: AudioStreamSynchronized = _player.sync_of(section_id)
	return sync.get_sync_stream_volume(_player.index_of(section_id, layer_id))


func test_setup_builds_one_synchronized_player_per_section() -> void:
	var p: MusicPlayer = _made(_track())
	for id: StringName in [&"a", &"b"]:
		var player: AudioStreamPlayer = p.player_of(id)
		assert_not_null(player)
		assert_eq(player.bus, &"Music")
		var sync: AudioStreamSynchronized = player.stream as AudioStreamSynchronized
		assert_not_null(sync)
		assert_eq(sync.stream_count, 3)
		assert_not_null(sync.get_sync_stream(p.index_of(id, &"mid")))
	assert_eq(p.index_of(&"a", &"top"), 2)
	assert_eq(p.index_of(&"a", &"nope"), -1)
	assert_false(p.is_playing())


func test_a_track_that_does_not_validate_builds_nothing() -> void:
	var t: MusicTrackDefinition = MusicTrackDefinition.new()
	_player = MusicPlayer.new()
	_player.params = _core
	_host.add_child(_player)
	assert_false(_player.setup(t))
	assert_eq(_player.get_child_count(), 0)
	assert_false(_player.start(), "nothing to start")


func test_start_plays_every_section_together_at_the_levels_of_the_intensity() -> void:
	_core.set_param(MusicParams.INTENSITY, 0.45)
	var p: MusicPlayer = _made(_track())
	assert_true(p.start())
	assert_true(p.is_playing())
	assert_true(p.player_of(&"a").playing)
	assert_true(p.player_of(&"b").playing, "the section that is not heard still runs, so it stays in step")
	assert_almost(_db(&"a", &"base"), 0.0, 0.01)
	assert_almost(_db(&"a", &"mid"), linear_to_db(0.5), 0.05)
	assert_almost(_db(&"a", &"top"), MusicConductor.SILENT_DB, 0.01)
	assert_almost(_db(&"b", &"base"), MusicConductor.SILENT_DB, 0.01, "the other section is silent")
	p.stop(0.0)


func test_the_levels_follow_the_director_parameter_with_smoothing() -> void:
	var p: MusicPlayer = _made(_track())
	p.start()
	assert_almost(_db(&"a", &"top"), MusicConductor.SILENT_DB, 0.01)
	_core.set_param(MusicParams.INTENSITY, 1.0)
	p.advance(0.5)
	assert_almost(p.conductor.intensity, 0.5, 0.0001, "rising takes 1 s for the whole range")
	assert_almost(_db(&"a", &"mid"), linear_to_db((0.5 - 0.3) / 0.3), 0.05)
	assert_almost(_db(&"a", &"top"), MusicConductor.SILENT_DB, 0.01)
	p.advance(0.5)
	assert_almost(_db(&"a", &"top"), 0.0, 0.05)
	_core.set_param(MusicParams.INTENSITY, 0.0)
	p.advance(1.0)
	assert_almost(p.conductor.intensity, 0.75, 0.0001, "falling is slower")
	p.stop(0.0)


func test_a_section_state_change_crossfades_on_the_bar_line() -> void:
	var p: MusicPlayer = _made(_track())
	var seen: Array[StringName] = []
	p.section_changed.connect(func(id: StringName) -> void: seen.append(id))
	p.start()
	_core.set_state(MusicParams.SECTION_GROUP, &"b")
	p.advance(1.5)
	assert_empty(seen)
	assert_almost(_db(&"a", &"base"), 0.0, 0.01, "still on section a before the line")
	p.advance(0.5)
	assert_eq(seen, [&"b"] as Array[StringName], "the line is at 2 s")
	p.advance(0.5)
	assert_lt(_db(&"a", &"base"), 0.0)
	assert_gt(_db(&"b", &"base"), MusicConductor.SILENT_DB)
	p.advance(0.6)
	assert_almost(_db(&"a", &"base"), MusicConductor.SILENT_DB, 0.01)
	assert_almost(_db(&"b", &"base"), 0.0, 0.05)
	p.stop(0.0)


func test_start_takes_the_section_the_director_already_names() -> void:
	_core.set_state(MusicParams.SECTION_GROUP, &"b")
	var p: MusicPlayer = _made(_track())
	p.start()
	assert_eq(p.conductor.current_section, &"b")
	assert_almost(_db(&"b", &"base"), 0.0, 0.01)
	assert_almost(_db(&"a", &"base"), MusicConductor.SILENT_DB, 0.01)
	p.stop(0.0)


func test_an_explicit_section_wins_over_the_state() -> void:
	_core.set_state(MusicParams.SECTION_GROUP, &"b")
	var p: MusicPlayer = _made(_track())
	p.start(&"a")
	assert_eq(p.conductor.current_section, &"a")
	p.stop(0.0)


func test_stop_fades_then_stops_the_players_and_start_plays_again() -> void:
	var p: MusicPlayer = _made(_track())
	p.start()
	p.stop(1.0)
	p.advance(0.5)
	assert_true(p.player_of(&"a").playing)
	assert_almost(_db(&"a", &"base"), linear_to_db(0.5), 0.05)
	p.advance(0.6)
	assert_false(p.is_playing())
	assert_false(p.player_of(&"a").playing)
	assert_false(p.player_of(&"b").playing)
	assert_true(p.start())
	assert_true(p.player_of(&"a").playing)
	assert_almost(_db(&"a", &"base"), 0.0, 0.01)
	p.stop(0.0)


func test_the_clock_runs_on_real_time_and_the_music_loops() -> void:
	var p: MusicPlayer = _made(_track(240.0, 1))
	p.start()
	await _wait(0.8)
	assert_gt(p.conductor.time, 0.5, "the stopwatch advanced by itself")
	assert_gt(p.conductor.bar(), 1, "bar lines passed")
	assert_true(p.player_of(&"a").playing, "a loop of 0.25 s is still playing after 3 loops")
	p.stop(0.0)


func test_leaving_the_tree_lets_go_of_the_director() -> void:
	var p: MusicPlayer = _made(_track())
	p.start()
	assert_eq(_core.state_changed.get_connections().size(), 1)
	_host.remove_child(p)
	assert_eq(_core.state_changed.get_connections().size(), 0)
	p.free()
