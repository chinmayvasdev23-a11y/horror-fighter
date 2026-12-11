extends TestCase
# PlaceholderMusic (S4.4): the code-built track is valid, its stems are the
# length of the loop and wrap without a jump.


func _sample(wav: AudioStreamWAV, index: int) -> int:
	return wav.data.decode_s16(index * 2)


func test_the_placeholder_track_validates_and_has_two_sections_of_four_stems() -> void:
	var track: MusicTrackDefinition = PlaceholderMusic.build_track()
	assert_empty(track.validate())
	assert_eq(track.section_ids(), [PlaceholderMusic.SECTION_CALM, PlaceholderMusic.SECTION_FIGHT] as Array[StringName])
	for sec: MusicSectionDefinition in track.sections:
		assert_eq(sec.layers.size(), 4)
	assert_almost(track.loop_seconds(), PlaceholderMusic.loop_seconds(), 0.0001)


func test_every_stem_loops_for_exactly_the_loop_and_wraps_without_a_jump() -> void:
	var track: MusicTrackDefinition = PlaceholderMusic.build_track()
	var frames: int = PlaceholderMusic.frame_count()
	var peak: float = PlaceholderMusic.STEM_PEAK * 32767.0
	for sec: MusicSectionDefinition in track.sections:
		for l: MusicLayerDefinition in sec.layers:
			var wav: AudioStreamWAV = l.stream as AudioStreamWAV
			assert_not_null(wav)
			var what: String = "%s/%s" % [sec.section_id, l.layer_id]
			assert_eq(wav.loop_mode, AudioStreamWAV.LOOP_FORWARD, what)
			assert_eq(wav.loop_end, frames, what)
			assert_eq(wav.data.size(), frames * 2, what)
			assert_almost(wav.get_length(), track.loop_seconds(), 0.001, what)
			var seam: float = absf(float(_sample(wav, frames - 1) - _sample(wav, 0)))
			assert_lt(seam, 0.15 * peak, "%s jumps by %d at the loop point" % [what, int(seam)])
			var largest: int = 0
			for i: int in range(0, frames, 7):
				largest = maxi(largest, absi(_sample(wav, i)))
			assert_between(float(largest), 0.9 * peak, peak + 2.0, what + " is normalised")


func test_the_stems_come_in_one_after_another_as_the_intensity_rises() -> void:
	var track: MusicTrackDefinition = PlaceholderMusic.build_track()
	var sec: MusicSectionDefinition = track.section(PlaceholderMusic.SECTION_FIGHT)
	var pad: MusicLayerDefinition = sec.layer(PlaceholderMusic.LAYER_PAD)
	var pulse: MusicLayerDefinition = sec.layer(PlaceholderMusic.LAYER_PULSE)
	var arp: MusicLayerDefinition = sec.layer(PlaceholderMusic.LAYER_ARP)
	var strings: MusicLayerDefinition = sec.layer(PlaceholderMusic.LAYER_STRINGS)
	assert_lt(pad.fade_in_start, pulse.fade_in_start)
	assert_lt(pulse.fade_in_start, arp.fade_in_start)
	assert_lt(arp.fade_in_start, strings.fade_in_start)
	assert_almost(strings.gain_at(1.0), 1.0)
	assert_almost(strings.gain_at(0.5), 0.0)


func test_a_fight_has_more_hits_than_calm() -> void:
	var track: MusicTrackDefinition = PlaceholderMusic.build_track()
	var calm: AudioStreamWAV = track.section(PlaceholderMusic.SECTION_CALM).layer(PlaceholderMusic.LAYER_PULSE).stream as AudioStreamWAV
	var fight: AudioStreamWAV = track.section(PlaceholderMusic.SECTION_FIGHT).layer(PlaceholderMusic.LAYER_PULSE).stream as AudioStreamWAV
	var beat: int = PlaceholderMusic.frame_count() / (PlaceholderMusic.BEATS_PER_BAR * PlaceholderMusic.LOOP_BARS)
	# Beat 1 of the second half of the first bar is silent in calm, a hit in a fight.
	var calm_level: int = absi(_sample(calm, beat + 600))
	var fight_level: int = absi(_sample(fight, beat + 600))
	assert_lt(calm_level, 200)
	assert_gt(fight_level, 2000)
