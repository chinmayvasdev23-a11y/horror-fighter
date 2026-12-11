extends TestCase
# SynthVoicePlayer and SynthBed on real AudioStreamGenerator playback (S4.3):
# the buffer is kept ahead, a starved buffer does not silence the sound for
# good, and the bed follows the director's parameters.

var _tree: SceneTree
var _host: Node


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_host = Node.new()
	_tree.root.add_child(_host)
	AudioBusSetup.ensure()


func after_each() -> void:
	_tree.root.remove_child(_host)
	_host.queue_free()


func _wait(seconds: float) -> void:
	await _tree.create_timer(seconds).timeout


func _made_player(manual: bool) -> SynthVoicePlayer:
	var src: DroneSynth = DroneSynth.new(SynthSource.DEFAULT_MIX_RATE, 9)
	src.set_param(&"gain", 1.0)
	var p: SynthVoicePlayer = SynthVoicePlayer.new()
	_host.add_child(p)
	p.setup(src, &"Dread")
	# A manual player is only pumped by the test, so the test can starve it.
	p.set_process(not manual)
	return p


func test_start_fills_the_buffer_ahead_and_plays() -> void:
	var p: SynthVoicePlayer = _made_player(true)
	p.start()
	assert_true(p.player.playing)
	assert_eq(p.player.bus, &"Dread")
	var lead: int = int(SynthVoicePlayer.LEAD_SECONDS * p.source.mix_rate)
	assert_between(float(p.queued_frames()), float(lead) * 0.9, float(lead) + 1.0)
	p.stop()


func test_one_pump_never_makes_more_than_a_chunk() -> void:
	var p: SynthVoicePlayer = _made_player(true)
	p.start()
	await _wait(0.3)
	var pushed: int = p.pump()
	var cap: int = int(SynthVoicePlayer.MAX_CHUNK_SECONDS * p.source.mix_rate)
	assert_between(float(pushed), 0.0, float(cap))
	p.stop()


func test_the_buffer_is_consumed_and_topped_up_as_time_passes() -> void:
	var p: SynthVoicePlayer = _made_player(false)
	p.start()
	var rate: float = p.source.mix_rate
	await _wait(1.0)
	# In a second at least a few tenths of a second of sound went through.
	assert_gt(float(p.frames_pushed), rate * 0.5, "frames pushed in 1 s: %d" % p.frames_pushed)
	assert_between(float(p.queued_frames()), 0.0, rate * SynthVoicePlayer.BUFFER_SECONDS)
	p.stop()


func test_a_starved_buffer_does_not_silence_the_sound_for_good() -> void:
	var p: SynthVoicePlayer = _made_player(true)
	p.start()
	var rate: float = p.source.mix_rate
	# No pumping for longer than the whole buffer: an underrun.
	await _wait(SynthVoicePlayer.BUFFER_SECONDS + 0.5)
	assert_eq(p.queued_frames(), 0, "the buffer ran dry")
	# On 4.7.2 with the dummy driver the player still reports playing here and
	# needs no restart; the player restarts it if it ever does stop (next test).
	# Pump again: the sound must come back and keep being consumed.
	p.pump()
	assert_true(p.player.playing, "playing after the underrun")
	assert_gt(float(p.underrun_count), 0.0, "the underrun was noticed")
	var queued_after: int = p.queued_frames()
	assert_gt(float(queued_after), rate * 0.1)
	await _wait(0.15)
	assert_true(p.queued_frames() < queued_after, "the refilled buffer is being played: %d -> %d" % [queued_after, p.queued_frames()])
	p.stop()


func test_a_player_that_stopped_is_started_again_by_the_next_pump() -> void:
	var p: SynthVoicePlayer = _made_player(true)
	p.start()
	assert_eq(p.restart_count, 0)
	p.player.stop()
	assert_false(p.player.playing)
	p.pump()
	assert_true(p.player.playing)
	assert_eq(p.restart_count, 1)
	assert_gt(float(p.queued_frames()), 1000.0)
	p.stop()


func test_stop_stops_and_is_not_restarted_by_the_frame_loop() -> void:
	var p: SynthVoicePlayer = _made_player(false)
	p.start()
	p.stop()
	await _wait(0.1)
	assert_false(p.player.playing)
	assert_false(p.is_wanted())


# The bed

func _core() -> AudioDirectorCore:
	return AudioDirectorCore.new(NullAudioBackend.new())


func _bed(core: AudioDirectorCore) -> SynthBed:
	var bed: SynthBed = SynthBed.new()
	bed.params = core
	_host.add_child(bed)
	return bed


func test_the_bed_has_five_sources_on_the_right_buses() -> void:
	var bed: SynthBed = _bed(_core())
	var buses: Array[StringName] = []
	for p: SynthVoicePlayer in bed.players():
		buses.append(p.player.bus)
	assert_eq(buses.size(), 5)
	assert_eq(buses.count(&"Dread"), 4)
	assert_eq(buses.count(&"Ambience"), 1)
	assert_eq(bed.wind.mix_rate, SynthSource.DEFAULT_MIX_RATE)


func test_the_bed_is_silent_until_a_gain_is_set() -> void:
	var core: AudioDirectorCore = _core()
	var bed: SynthBed = _bed(core)
	bed.start()
	await _wait(0.2)
	for src: SynthSource in [bed.heartbeat, bed.drone, bed.riser, bed.wind, bed.whisper]:
		assert_true(src.is_silent())
	bed.stop()


func test_the_bed_follows_the_director_parameters() -> void:
	var core: AudioDirectorCore = _core()
	var bed: SynthBed = _bed(core)
	core.set_param(SynthParams.HEARTBEAT_GAIN, 0.8)
	core.set_param(SynthParams.HEARTBEAT_RATE, 120.0)
	core.set_param(SynthParams.DRONE_DEPTH, 0.9)
	core.set_param(SynthParams.RISER_SPEED, -0.2)
	core.set_param(SynthParams.WIND_AMOUNT, 0.1)
	core.set_param(SynthParams.WHISPER_DENSITY, 2.0)
	bed.update_params()
	assert_almost(bed.heartbeat.get_param(&"gain"), 0.8)
	assert_almost(bed.heartbeat.get_param(&"rate"), 120.0)
	assert_almost(bed.drone.get_param(&"depth"), 0.9)
	assert_almost(bed.riser.get_param(&"speed"), -0.2)
	assert_almost(bed.wind.get_param(&"amount"), 0.1)
	assert_almost(bed.whisper.get_param(&"density"), 2.0)
	# Parameters the director never set keep the source's own default.
	assert_almost(bed.drone.get_param(&"gain"), 0.0)
	assert_almost(bed.wind.get_param(&"gain"), 0.0)


func test_a_running_bed_makes_sound_when_its_gain_is_raised() -> void:
	var core: AudioDirectorCore = _core()
	var bed: SynthBed = _bed(core)
	bed.start()
	core.set_param(SynthParams.DRONE_GAIN, 1.0)
	core.set_param(SynthParams.WIND_GAIN, 1.0)
	await _wait(0.4)
	assert_false(bed.drone.is_silent())
	assert_false(bed.wind.is_silent())
	assert_true(bed.heartbeat.is_silent())
	for p: SynthVoicePlayer in bed.players():
		assert_true(p.player.playing)
		assert_gt(float(p.frames_pushed), 1000.0)
	bed.stop()
	for p: SynthVoicePlayer in bed.players():
		assert_false(p.player.playing)
