extends TestCase
# AudioDirectorCore against a NullAudioBackend: lookup, limits, cooldowns,
# stream choice, parameters with curves, states and the bus low-pass.

var _backend: NullAudioBackend
var _core: AudioDirectorCore


func before_each() -> void:
	_backend = NullAudioBackend.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	_core = AudioDirectorCore.new(_backend, rng)
	# The tests post unknown events and register bad ones on purpose.
	GameLog.mute(&"audio")


func after_each() -> void:
	GameLog.mute(&"audio", false)


func _stream() -> AudioStream:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	wav.data = PackedByteArray([0, 0, 0, 0])
	return wav


func _event(id: StringName, stream_count: int = 1) -> AudioEventDefinition:
	var def: AudioEventDefinition = AudioEventDefinition.new()
	def.event_id = id
	for i: int in stream_count:
		def.streams.append(_stream())
	return def


func _binding(param: StringName, target: AudioParamBinding.Target, out_min: float, out_max: float) -> AudioParamBinding:
	var b: AudioParamBinding = AudioParamBinding.new()
	b.param = param
	b.target = target
	b.out_min = out_min
	b.out_max = out_max
	return b


func test_unknown_event_plays_nothing() -> void:
	assert_eq(_core.post(&"missing"), AudioDirectorCore.INVALID_HANDLE)
	assert_empty(_backend.started)


func test_invalid_definition_is_not_registered() -> void:
	var bad: AudioEventDefinition = _event(&"bad")
	bad.streams.clear()
	assert_false(_core.register(bad))
	assert_false(_core.has_event(&"bad"))
	assert_false(_core.register(null))
	assert_true(_core.register(_event(&"good")))
	assert_true(_core.has_event(&"good"))
	assert_eq(_core.event_ids().size(), 1)


func test_post_starts_a_voice_with_the_event_settings() -> void:
	var def: AudioEventDefinition = _event(&"hit")
	def.bus = &"Dread"
	def.volume_db = -4.0
	def.base_pitch = 1.5
	def.spatial = true
	def.max_distance = 30.0
	_core.register(def)
	var at: Vector3 = Vector3(1, 2, 3)
	var handle: int = _core.post(&"hit", at)
	assert_ne(handle, AudioDirectorCore.INVALID_HANDLE)
	assert_true(_core.is_playing(handle))
	assert_eq(_backend.started.size(), 1)
	var first: Dictionary = _backend.started[0]
	assert_eq(first["bus"], &"Dread")
	assert_almost(float(first["volume_db"]), -4.0)
	assert_almost(float(first["pitch"]), 1.5)
	assert_eq(first["emitter"], at)
	assert_true(bool(first["spatial"]))
	assert_almost(float(first["max_distance"]), 30.0)


func test_handles_are_unique() -> void:
	_core.register(_event(&"a"))
	var first: int = _core.post(&"a")
	var second: int = _core.post(&"a")
	assert_ne(first, second)


func test_pitch_variation_stays_in_range_and_varies() -> void:
	var def: AudioEventDefinition = _event(&"hit")
	def.pitch_variation = 0.08
	_core.register(def)
	var seen: Dictionary = {}
	for i: int in 40:
		var handle: int = _core.post(&"hit")
		var pitch: float = _core.mix_of(handle).y
		assert_between(pitch, 0.92, 1.08)
		seen[snappedf(pitch, 0.001)] = true
		_core.stop(handle)
	assert_gt(float(seen.size()), 10.0, "pitch differs from hit to hit")


func test_streams_do_not_repeat_back_to_back() -> void:
	var def: AudioEventDefinition = _event(&"step", 3)
	_core.register(def)
	var previous: AudioStream = null
	var distinct: Dictionary = {}
	for i: int in 30:
		var handle: int = _core.post(&"step")
		var stream: AudioStream = _backend.started[_backend.started.size() - 1]["stream"]
		assert_true(stream != previous, "stream repeated at post %d" % i)
		distinct[stream.get_instance_id()] = true
		previous = stream
		_core.stop(handle)
	assert_eq(distinct.size(), 3, "every stream gets used")


func test_cooldown_uses_ticked_time() -> void:
	var def: AudioEventDefinition = _event(&"blip")
	def.cooldown = 0.5
	_core.register(def)
	assert_ne(_core.post(&"blip"), AudioDirectorCore.INVALID_HANDLE)
	assert_eq(_core.post(&"blip"), AudioDirectorCore.INVALID_HANDLE, "same instant")
	_core.tick(0.4)
	assert_eq(_core.post(&"blip"), AudioDirectorCore.INVALID_HANDLE, "still cooling")
	_core.tick(0.2)
	assert_ne(_core.post(&"blip"), AudioDirectorCore.INVALID_HANDLE, "cooled down")


func test_max_instances_drops_the_new_sound() -> void:
	var def: AudioEventDefinition = _event(&"ring")
	def.max_instances = 2
	_core.register(def)
	var a: int = _core.post(&"ring")
	var b: int = _core.post(&"ring")
	assert_eq(_core.post(&"ring"), AudioDirectorCore.INVALID_HANDLE)
	assert_eq(_core.playing_count(&"ring"), 2)
	_backend.finish(a)
	assert_eq(_core.playing_count(&"ring"), 1, "a finished voice frees its slot")
	assert_ne(_core.post(&"ring"), AudioDirectorCore.INVALID_HANDLE)
	assert_true(_core.is_playing(b))


func test_max_instances_can_stop_the_oldest() -> void:
	var def: AudioEventDefinition = _event(&"ring")
	def.max_instances = 2
	def.limit_mode = AudioEventDefinition.LimitMode.STOP_OLDEST
	_core.register(def)
	var a: int = _core.post(&"ring")
	var b: int = _core.post(&"ring")
	var c: int = _core.post(&"ring")
	assert_ne(c, AudioDirectorCore.INVALID_HANDLE)
	assert_false(_core.is_playing(a), "the oldest was stopped")
	assert_true(_core.is_playing(b))
	assert_true(_core.is_playing(c))
	assert_eq(_backend.stopped.size(), 1)
	assert_eq(int(_backend.stopped[0][0]), a)


func test_limits_are_per_event() -> void:
	var one: AudioEventDefinition = _event(&"one")
	one.max_instances = 1
	_core.register(one)
	_core.register(_event(&"two"))
	_core.post(&"one")
	assert_ne(_core.post(&"two"), AudioDirectorCore.INVALID_HANDLE)
	assert_eq(_core.post(&"one"), AudioDirectorCore.INVALID_HANDLE)


func test_a_refused_start_leaves_no_trace() -> void:
	var def: AudioEventDefinition = _event(&"blip")
	def.cooldown = 1.0
	_core.register(def)
	_backend.refuse_starts = true
	assert_eq(_core.post(&"blip"), AudioDirectorCore.INVALID_HANDLE)
	assert_eq(_core.playing_count(&"blip"), 0)
	_backend.refuse_starts = false
	assert_ne(_core.post(&"blip"), AudioDirectorCore.INVALID_HANDLE, "the refused post did not start the cooldown")


func test_stop_is_immediate_or_faded_and_ignores_unknown_handles() -> void:
	_core.register(_event(&"a"))
	var h: int = _core.post(&"a")
	_core.stop(h, 0.5)
	assert_false(_core.is_playing(h))
	assert_eq(_backend.stopped.size(), 1)
	assert_almost(float(_backend.stopped[0][1]), 0.5)
	_core.stop(h)
	_core.stop(9999)
	assert_eq(_backend.stopped.size(), 1, "a handle already stopped is ignored")


func test_stop_all() -> void:
	_core.register(_event(&"a"))
	_core.post(&"a")
	_core.post(&"a")
	_core.stop_all()
	assert_eq(_core.playing_count(&"a"), 0)
	assert_eq(_backend.stopped.size(), 2)


func test_global_param_drives_volume_of_playing_and_new_voices() -> void:
	var def: AudioEventDefinition = _event(&"drone")
	def.volume_db = -3.0
	var b: AudioParamBinding = _binding(&"tension", AudioParamBinding.Target.VOLUME_DB, -20.0, 0.0)
	def.bindings.append(b)
	_core.register(def)
	var h: int = _core.post(&"drone")
	assert_almost(_backend.level_of(h).x, -23.0, 0.001, "unset parameter uses the binding default (0): -3 + -20")
	_core.set_param(&"tension", 1.0)
	assert_almost(_backend.level_of(h).x, -3.0, 0.001)
	_core.set_param(&"tension", 0.5)
	assert_almost(_backend.level_of(h).x, -13.0, 0.001)
	var later: int = _core.post(&"drone")
	assert_almost(_backend.level_of(later).x, -13.0, 0.001, "a voice started later sees the current value")


func test_param_drives_pitch_with_a_curve() -> void:
	var def: AudioEventDefinition = _event(&"heart")
	var b: AudioParamBinding = _binding(&"rate", AudioParamBinding.Target.PITCH, 1.0, 2.0)
	var curve: Curve = Curve.new()
	curve.add_point(Vector2(0.0, 0.0), 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	curve.add_point(Vector2(1.0, 1.0), 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	b.curve = curve
	def.bindings.append(b)
	_core.register(def)
	var h: int = _core.post(&"heart", null, {"rate": 0.5})
	assert_almost(_backend.level_of(h).y, 1.5, 0.01)


func test_voice_param_wins_over_global() -> void:
	var def: AudioEventDefinition = _event(&"drone")
	def.bindings.append(_binding(&"tension", AudioParamBinding.Target.VOLUME_DB, -20.0, 0.0))
	_core.register(def)
	_core.set_param(&"tension", 1.0)
	var own: int = _core.post(&"drone", null, {"tension": 0.0})
	var shared: int = _core.post(&"drone")
	assert_almost(_backend.level_of(own).x, -20.0, 0.001)
	assert_almost(_backend.level_of(shared).x, 0.0, 0.001)
	assert_true(_core.set_param_on(shared, &"tension", 0.5))
	assert_almost(_backend.level_of(shared).x, -10.0, 0.001)
	_core.set_param(&"tension", 0.0)
	assert_almost(_backend.level_of(shared).x, -10.0, 0.001, "its own value stays")
	assert_almost(_backend.level_of(own).x, -20.0, 0.001)
	assert_false(_core.set_param_on(9999, &"tension", 1.0))


func test_pitch_variation_roll_survives_param_changes() -> void:
	var def: AudioEventDefinition = _event(&"hit")
	def.pitch_variation = 0.1
	def.bindings.append(_binding(&"p", AudioParamBinding.Target.PITCH, 1.0, 1.0))
	_core.register(def)
	var h: int = _core.post(&"hit")
	var before: float = _backend.level_of(h).y
	_core.set_param(&"p", 0.7)
	assert_almost(_backend.level_of(h).y, before, 0.0001)


func test_lowpass_follows_the_lowest_cutoff_and_opens_again() -> void:
	var low: AudioEventDefinition = _event(&"muffled")
	low.bus = &"Music"
	var b1: AudioParamBinding = _binding(&"duck", AudioParamBinding.Target.LOWPASS_HZ, AudioBusSetup.LOWPASS_OPEN_HZ, 400.0)
	low.bindings.append(b1)
	var mild: AudioEventDefinition = _event(&"mild")
	mild.bus = &"Music"
	mild.bindings.append(_binding(&"duck", AudioParamBinding.Target.LOWPASS_HZ, AudioBusSetup.LOWPASS_OPEN_HZ, 4000.0))
	_core.register(low)
	_core.register(mild)
	var a: int = _core.post(&"muffled")
	assert_empty(_backend.muffles, "nothing asked for muffling yet (cutoff at its open value)")
	_core.set_param(&"duck", 1.0)
	assert_almost(float(_backend.muffles[&"Music"]), 400.0, 1.0)
	var m: int = _core.post(&"mild")
	assert_almost(float(_backend.muffles[&"Music"]), 400.0, 1.0, "the lowest cutoff wins")
	_core.stop(a)
	assert_almost(float(_backend.muffles[&"Music"]), 4000.0, 1.0)
	_backend.finish(m)
	assert_almost(float(_backend.muffles[&"Music"]), AudioBusSetup.LOWPASS_OPEN_HZ, 0.01, "no voice asks any more: open")


func test_states_are_kept_and_announced_once() -> void:
	var seen: Array[String] = []
	_core.state_changed.connect(func(group: StringName, state: StringName) -> void: seen.append("%s=%s" % [group, state]))
	assert_eq(_core.get_state(&"music_mode"), &"")
	_core.set_state(&"music_mode", &"boss")
	_core.set_state(&"music_mode", &"boss")
	_core.set_state(&"music_mode", &"calm")
	assert_eq(_core.get_state(&"music_mode"), &"calm")
	assert_eq(seen.size(), 2)
	assert_eq(seen[0], "music_mode=boss")


func test_start_and_end_signals() -> void:
	var log: Array[String] = []
	_core.voice_started.connect(func(handle: int, event_id: StringName) -> void: log.append("start %d %s" % [handle, event_id]))
	_core.voice_ended.connect(func(handle: int, event_id: StringName) -> void: log.append("end %d %s" % [handle, event_id]))
	_core.register(_event(&"a"))
	var h: int = _core.post(&"a")
	_backend.finish(h)
	assert_eq(log.size(), 2)
	assert_eq(log[1], "end %d a" % h)
	assert_false(_core.is_playing(h))
