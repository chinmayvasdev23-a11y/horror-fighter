extends TestCase
# MusicLayerDefinition, MusicSectionDefinition and MusicTrackDefinition (S4.4):
# the intensity ramp of a stem, and what validate() refuses.


func _silent_wav(seconds: float) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	var frames: int = int(seconds * 8000.0)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(frames * 2)
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	wav.data = bytes
	return wav


func _layer(layer_id: StringName, seconds: float = 2.0) -> MusicLayerDefinition:
	var l: MusicLayerDefinition = MusicLayerDefinition.new()
	l.layer_id = layer_id
	l.stream = _silent_wav(seconds)
	return l


func _section(section_id: StringName, ids: Array[StringName], seconds: float = 2.0) -> MusicSectionDefinition:
	var s: MusicSectionDefinition = MusicSectionDefinition.new()
	s.section_id = section_id
	var list: Array[MusicLayerDefinition] = []
	for id: StringName in ids:
		list.append(_layer(id, seconds))
	s.layers = list
	return s


# 120 bpm, 4 beats: a bar is 2 s, and loop_bars 1 makes the loop 2 s.
func _track(sections: Array[MusicSectionDefinition]) -> MusicTrackDefinition:
	var t: MusicTrackDefinition = MusicTrackDefinition.new()
	t.track_id = &"t"
	t.bpm = 120.0
	t.beats_per_bar = 4
	t.loop_bars = 1
	t.sections = sections
	return t


func test_a_stem_ramps_between_its_two_intensities() -> void:
	var l: MusicLayerDefinition = _layer(&"a")
	l.fade_in_start = 0.2
	l.fade_in_end = 0.6
	assert_almost(l.gain_at(0.0), 0.0)
	assert_almost(l.gain_at(0.2), 0.0)
	assert_almost(l.gain_at(0.4), 0.5)
	assert_almost(l.gain_at(0.6), 1.0)
	assert_almost(l.gain_at(1.0), 1.0)


func test_a_stem_with_equal_ends_switches_on_at_that_intensity() -> void:
	var l: MusicLayerDefinition = _layer(&"a")
	l.fade_in_start = 0.5
	l.fade_in_end = 0.5
	assert_almost(l.gain_at(0.49), 0.0)
	assert_almost(l.gain_at(0.5), 1.0)
	var always: MusicLayerDefinition = _layer(&"b")
	assert_almost(always.gain_at(0.0), 1.0, 0.0001, "a stem from 0 to 0 is always heard")


func test_layer_validate_names_each_problem() -> void:
	assert_empty(_layer(&"a").validate())
	var bad: MusicLayerDefinition = MusicLayerDefinition.new()
	bad.fade_in_start = 0.6
	bad.fade_in_end = 0.2
	bad.max_db = 12.0
	var errors: String = "; ".join(bad.validate())
	assert_true(errors.contains("no layer_id"), errors)
	assert_true(errors.contains("no stream"), errors)
	assert_true(errors.contains("before fade_in_start"), errors)
	assert_true(errors.contains("+6 dB"), errors)


func test_section_finds_a_layer_and_refuses_repeats_and_empties() -> void:
	var s: MusicSectionDefinition = _section(&"s", [&"a", &"b"])
	assert_empty(s.validate())
	assert_not_null(s.layer(&"b"))
	assert_null(s.layer(&"zzz"))
	var twice: MusicSectionDefinition = _section(&"s", [&"a", &"a"])
	assert_true("; ".join(twice.validate()).contains("twice"))
	var none: MusicSectionDefinition = MusicSectionDefinition.new()
	var errors: String = "; ".join(none.validate())
	assert_true(errors.contains("no section_id"), errors)
	assert_true(errors.contains("no layers"), errors)


func test_section_refuses_more_layers_than_the_engine_allows() -> void:
	var ids: Array[StringName] = []
	for i: int in AudioStreamSynchronized.MAX_STREAMS + 1:
		ids.append(StringName("l%d" % i))
	var s: MusicSectionDefinition = _section(&"big", ids)
	assert_true("; ".join(s.validate()).contains("more than"))


func test_track_times_and_lookups() -> void:
	var t: MusicTrackDefinition = _track([_section(&"a", [&"x"]), _section(&"b", [&"x"])])
	assert_almost(t.bar_seconds(), 2.0)
	t.loop_bars = 3
	assert_almost(t.loop_seconds(), 6.0)
	assert_eq(t.section_ids(), [&"a", &"b"] as Array[StringName])
	assert_not_null(t.section(&"b"))
	assert_null(t.section(&"c"))


func test_track_validate_refuses_no_sections_repeats_and_wrong_lengths() -> void:
	var empty: MusicTrackDefinition = _track([])
	empty.track_id = &""
	var errors: String = "; ".join(empty.validate())
	assert_true(errors.contains("no track_id"), errors)
	assert_true(errors.contains("no sections"), errors)
	var ok: MusicTrackDefinition = _track([_section(&"a", [&"x"]), _section(&"b", [&"x"])])
	assert_empty(ok.validate())
	var twice: MusicTrackDefinition = _track([_section(&"a", [&"x"]), _section(&"a", [&"x"])])
	assert_true("; ".join(twice.validate()).contains("twice"))
	# One stem 1 s long in a 2 s loop.
	var short: MusicTrackDefinition = _track([_section(&"a", [&"x"], 1.0)])
	var short_errors: String = "; ".join(short.validate())
	assert_true(short_errors.contains("the loop is"), short_errors)


func test_a_stream_that_does_not_know_its_length_is_accepted() -> void:
	var s: MusicSectionDefinition = _section(&"a", [&"x"])
	s.layers[0].stream = AudioStreamGenerator.new()
	var t: MusicTrackDefinition = _track([s])
	assert_empty(t.validate(), "a generator reports length 0")
