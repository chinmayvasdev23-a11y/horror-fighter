extends TestCase
# MusicConductor (S4.4): smoothed intensity, section changes on bar lines,
# equal-power crossfades, stem levels and the fade-out.

const BAR: float = 2.0

var _seen_sections: Array[StringName] = []
var _seen_bars: Array[int] = []
var _faded: int = 0


func before_each() -> void:
	_seen_sections.clear()
	_seen_bars.clear()
	_faded = 0


func _wav() -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(16000 * 2 * 2)
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 16000
	wav.data = bytes
	return wav


func _layer(layer_id: StringName, from: float, full: float, db: float = 0.0) -> MusicLayerDefinition:
	var l: MusicLayerDefinition = MusicLayerDefinition.new()
	l.layer_id = layer_id
	l.stream = _wav()
	l.fade_in_start = from
	l.fade_in_end = full
	l.max_db = db
	return l


func _section(section_id: StringName) -> MusicSectionDefinition:
	var s: MusicSectionDefinition = MusicSectionDefinition.new()
	s.section_id = section_id
	var list: Array[MusicLayerDefinition] = [_layer(&"base", 0.0, 0.0), _layer(&"mid", 0.2, 0.6), _layer(&"top", 0.8, 1.0, -6.0)]
	s.layers = list
	return s


# Bar 2 s (120 bpm, 4/4), crossfade 1 s, intensity rises in 1 s and falls in 4 s.
func _conductor() -> MusicConductor:
	var t: MusicTrackDefinition = MusicTrackDefinition.new()
	t.track_id = &"t"
	t.bpm = 120.0
	t.beats_per_bar = 4
	t.loop_bars = 1
	t.crossfade_seconds = 1.0
	t.intensity_rise_seconds = 1.0
	t.intensity_fall_seconds = 4.0
	t.sections = [_section(&"calm"), _section(&"fight")]
	var c: MusicConductor = MusicConductor.new(t)
	c.section_changed.connect(_on_section)
	c.bar_started.connect(_on_bar)
	c.faded_out.connect(_on_faded)
	return c


func _on_section(section_id: StringName) -> void:
	_seen_sections.append(section_id)


func _on_bar(bar: int) -> void:
	_seen_bars.append(bar)


func _on_faded() -> void:
	_faded += 1


func test_a_track_without_sections_does_not_start() -> void:
	var t: MusicTrackDefinition = MusicTrackDefinition.new()
	var c: MusicConductor = MusicConductor.new(t)
	assert_false(c.start())
	assert_false(c.is_running())


func test_start_uses_the_named_section_or_the_first() -> void:
	var c: MusicConductor = _conductor()
	assert_true(c.start(&"fight"))
	assert_eq(c.current_section, &"fight")
	assert_almost(c.section_weight(&"fight"), 1.0)
	assert_almost(c.section_weight(&"calm"), 0.0)
	assert_true(c.start(&"nonsense"))
	assert_eq(c.current_section, &"calm")
	assert_true(c.start())
	assert_eq(c.current_section, &"calm")


func test_the_intensity_starts_where_it_was_asked_and_then_rises_and_falls_at_their_own_speeds() -> void:
	var c: MusicConductor = _conductor()
	c.set_intensity(0.6)
	c.start()
	assert_almost(c.intensity, 0.6, 0.0001, "no fade at the start")
	c.set_intensity(1.0)
	c.tick(0.2)
	assert_almost(c.intensity, 0.8, 0.0001, "rises 1 per second")
	c.tick(1.0)
	assert_almost(c.intensity, 1.0)
	c.set_intensity(0.0)
	c.tick(1.0)
	assert_almost(c.intensity, 0.75, 0.0001, "falls 0.25 per second")


func test_the_intensity_is_clamped() -> void:
	var c: MusicConductor = _conductor()
	c.set_intensity(4.0)
	assert_almost(c.target_intensity, 1.0)
	c.set_intensity(-1.0)
	assert_almost(c.target_intensity, 0.0)


func test_a_section_request_waits_for_the_bar_line() -> void:
	var c: MusicConductor = _conductor()
	c.start()
	c.tick(0.5)
	assert_true(c.request_section(&"fight"))
	assert_eq(c.pending_section, &"fight")
	c.tick(1.4)
	assert_eq(c.current_section, &"calm", "t = 1.9: still before the bar line")
	assert_empty(_seen_sections)
	c.tick(0.2)
	assert_eq(c.current_section, &"fight", "t = 2.1: the line passed")
	assert_eq(_seen_sections, [&"fight"] as Array[StringName])
	assert_eq(_seen_bars, [1] as Array[int])
	assert_eq(c.pending_section, &"")
	assert_almost(c.section_weight(&"fight"), 0.1, 0.0001, "only the 0.1 s after the line counts")


func test_the_sections_crossfade_over_the_set_time() -> void:
	var c: MusicConductor = _conductor()
	c.start()
	c.request_section(&"fight")
	c.tick(2.0)
	assert_almost(c.section_weight(&"fight"), 0.0, 0.0001, "the fade starts on the line, not before")
	c.tick(0.5)
	assert_almost(c.section_weight(&"fight"), 0.5, 0.0001, "half way after 0.5 s of a 1 s fade")
	assert_almost(c.section_weight(&"calm"), 0.5, 0.0001)
	c.tick(0.5)
	assert_almost(c.section_weight(&"fight"), 1.0)
	assert_almost(c.section_weight(&"calm"), 0.0)


func test_the_crossfade_keeps_the_power_level() -> void:
	var c: MusicConductor = _conductor()
	c.start()
	c.request_section(&"fight")
	c.tick(2.0)
	c.tick(0.3)
	var a: float = c.section_gain(&"calm")
	var b: float = c.section_gain(&"fight")
	assert_almost(a * a + b * b, 1.0, 0.0001, "equal power")
	assert_gt(a, 0.0)
	assert_gt(b, 0.0)


func test_asking_for_the_playing_section_cancels_a_change() -> void:
	var c: MusicConductor = _conductor()
	c.start()
	c.request_section(&"fight")
	c.request_section(&"calm")
	assert_eq(c.pending_section, &"")
	c.tick(2.5)
	assert_eq(c.current_section, &"calm")
	assert_empty(_seen_sections)


func test_an_unknown_section_is_refused() -> void:
	var c: MusicConductor = _conductor()
	c.start()
	assert_false(c.request_section(&"nope"))
	assert_eq(c.pending_section, &"")


func test_a_long_step_crosses_every_bar_line_and_changes_once() -> void:
	var c: MusicConductor = _conductor()
	c.start()
	c.request_section(&"fight")
	c.tick(2.0 * BAR + 0.5)
	assert_eq(_seen_bars, [1, 2] as Array[int])
	assert_eq(_seen_sections, [&"fight"] as Array[StringName])
	assert_eq(c.bar(), 2)


func test_stem_levels_follow_the_intensity() -> void:
	var c: MusicConductor = _conductor()
	c.set_intensity(0.4)
	c.start()
	assert_almost(c.layer_gain(&"calm", &"base"), 1.0)
	assert_almost(c.layer_gain(&"calm", &"mid"), 0.5, 0.0001)
	assert_almost(c.layer_gain(&"calm", &"top"), 0.0)
	assert_almost(c.layer_db(&"calm", &"base"), 0.0, 0.001)
	assert_almost(c.layer_db(&"calm", &"mid"), linear_to_db(0.5), 0.001)
	assert_almost(c.layer_db(&"calm", &"top"), MusicConductor.SILENT_DB, 0.0001)
	assert_almost(c.layer_db(&"fight", &"base"), MusicConductor.SILENT_DB, 0.0001, "the other section is silent")


func test_a_stem_reaches_its_own_top_level() -> void:
	var c: MusicConductor = _conductor()
	c.set_intensity(1.0)
	c.start()
	assert_almost(c.layer_db(&"calm", &"top"), -6.0, 0.001)


func test_unknown_ids_are_silent() -> void:
	var c: MusicConductor = _conductor()
	c.start()
	assert_almost(c.layer_gain(&"nope", &"base"), 0.0)
	assert_almost(c.layer_gain(&"calm", &"nope"), 0.0)


func test_stop_fades_everything_out_and_then_reports_it() -> void:
	var c: MusicConductor = _conductor()
	c.start()
	c.stop(1.0)
	c.tick(0.5)
	assert_almost(c.layer_gain(&"calm", &"base"), 0.5, 0.0001, "half way")
	assert_true(c.is_running())
	assert_eq(_faded, 0)
	c.tick(0.5)
	assert_false(c.is_running())
	assert_eq(_faded, 1)
	assert_almost(c.layer_db(&"calm", &"base"), MusicConductor.SILENT_DB, 0.0001)


func test_stop_with_no_fade_is_at_once() -> void:
	var c: MusicConductor = _conductor()
	c.start()
	c.stop(0.0)
	assert_false(c.is_running())
	assert_eq(_faded, 1)
	c.stop(0.0)
	assert_eq(_faded, 1, "a stopped conductor ignores stop()")


func test_start_after_a_stop_plays_again_at_full_level() -> void:
	var c: MusicConductor = _conductor()
	c.start()
	c.stop(0.0)
	assert_true(c.start())
	assert_almost(c.layer_gain(&"calm", &"base"), 1.0)


func test_nothing_moves_before_start_or_with_no_time() -> void:
	var c: MusicConductor = _conductor()
	c.tick(1.0)
	assert_almost(c.time, 0.0)
	c.start()
	c.tick(0.0)
	c.tick(-1.0)
	assert_almost(c.time, 0.0)
