extends TestCase
# NativeAudioBackend and the director on real players: voices are pooled,
# follow their emitter, fade out, and the pool refuses instead of stealing.

var _host: Node
var _tree: SceneTree


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_host = Node.new()
	_tree.root.add_child(_host)
	AudioBusSetup.ensure()


func after_each() -> void:
	_tree.root.remove_child(_host)
	_host.queue_free()


func _stream() -> AudioStream:
	# One second of silence: long enough not to end during a test.
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	var data: PackedByteArray = PackedByteArray()
	data.resize(16000)
	wav.data = data
	return wav


func _children_of_type(type_name: String) -> int:
	var count: int = 0
	for child: Node in _host.get_children():
		if child.get_class() == type_name:
			count += 1
	return count


func test_a_voice_plays_on_the_named_bus_and_is_reused() -> void:
	var backend: NativeAudioBackend = NativeAudioBackend.new(_host)
	assert_true(backend.start_voice(1, _stream(), &"SFX", -6.0, 1.25, null, false, 0.0))
	assert_eq(backend.active_count(), 1)
	assert_eq(_children_of_type("AudioStreamPlayer"), 1)
	var player: AudioStreamPlayer = _host.get_child(0) as AudioStreamPlayer
	assert_eq(player.bus, &"SFX")
	assert_almost(player.volume_db, -6.0)
	assert_almost(player.pitch_scale, 1.25)
	assert_true(player.playing)
	backend.update_voice(1, -12.0, 0.8)
	assert_almost(player.volume_db, -12.0)
	assert_almost(player.pitch_scale, 0.8)
	backend.stop_voice(1, 0.0)
	assert_eq(backend.active_count(), 0)
	assert_false(player.playing)
	assert_true(backend.start_voice(2, _stream(), &"UI", 0.0, 1.0, null, false, 0.0))
	assert_eq(backend.player_count(), 1, "the idle player was reused")
	backend.stop_voice(2, 0.0)


func test_a_fade_lowers_the_volume_then_ends_the_voice() -> void:
	var backend: NativeAudioBackend = NativeAudioBackend.new(_host)
	var finished: Array[int] = []
	backend.voice_finished.connect(func(handle: int) -> void: finished.append(handle))
	backend.start_voice(5, _stream(), &"Ambience", 0.0, 1.0, null, false, 0.0)
	var player: AudioStreamPlayer = _host.get_child(0) as AudioStreamPlayer
	backend.stop_voice(5, 1.0)
	backend.tick(0.5)
	assert_lt(player.volume_db, -20.0, "half way down")
	assert_gt(player.volume_db, NativeAudioBackend.SILENT_DB)
	assert_empty(finished)
	backend.tick(0.6)
	assert_eq(finished, [5] as Array[int])
	assert_eq(backend.active_count(), 0)
	assert_false(player.playing)


func test_a_spatial_voice_follows_its_emitter() -> void:
	var backend: NativeAudioBackend = NativeAudioBackend.new(_host)
	var emitter: Node3D = Node3D.new()
	_host.add_child(emitter)
	emitter.global_position = Vector3(2, 0, 0)
	assert_true(backend.start_voice(1, _stream(), &"SFX", 0.0, 1.0, emitter, true, 25.0))
	var player: AudioStreamPlayer3D = null
	for child: Node in _host.get_children():
		if child is AudioStreamPlayer3D:
			player = child as AudioStreamPlayer3D
	assert_not_null(player)
	assert_vec_almost(player.global_position, Vector3(2, 0, 0))
	assert_almost(player.max_distance, 25.0)
	emitter.global_position = Vector3(-4, 1, 3)
	backend.tick(0.016)
	assert_vec_almost(player.global_position, Vector3(-4, 1, 3))
	# An emitter that goes away leaves the sound where it was.
	_host.remove_child(emitter)
	emitter.free()
	backend.tick(0.016)
	assert_vec_almost(player.global_position, Vector3(-4, 1, 3))
	backend.stop_voice(1, 0.0)


func test_a_spatial_event_without_a_position_plays_flat() -> void:
	var backend: NativeAudioBackend = NativeAudioBackend.new(_host)
	assert_true(backend.start_voice(1, _stream(), &"SFX", 0.0, 1.0, null, true, 0.0))
	assert_eq(_children_of_type("AudioStreamPlayer3D"), 0)
	assert_eq(_children_of_type("AudioStreamPlayer"), 1)
	backend.stop_voice(1, 0.0)


func test_the_pool_refuses_when_full() -> void:
	var backend: NativeAudioBackend = NativeAudioBackend.new(_host)
	var stream: AudioStream = _stream()
	for i: int in NativeAudioBackend.MAX_PLAYERS_2D:
		assert_true(backend.start_voice(i + 1, stream, &"SFX", 0.0, 1.0, null, false, 0.0))
	assert_false(backend.start_voice(999, stream, &"SFX", 0.0, 1.0, null, false, 0.0))
	assert_eq(backend.active_count(), NativeAudioBackend.MAX_PLAYERS_2D)
	backend.stop_voice(1, 0.0)
	assert_true(backend.start_voice(999, stream, &"SFX", 0.0, 1.0, null, false, 0.0), "a freed player is available again")
	for i: int in range(2, NativeAudioBackend.MAX_PLAYERS_2D + 1):
		backend.stop_voice(i, 0.0)
	backend.stop_voice(999, 0.0)


func test_a_voice_that_stopped_by_itself_is_noticed() -> void:
	var backend: NativeAudioBackend = NativeAudioBackend.new(_host)
	var finished: Array[int] = []
	backend.voice_finished.connect(func(handle: int) -> void: finished.append(handle))
	backend.start_voice(3, _stream(), &"SFX", 0.0, 1.0, null, false, 0.0)
	(_host.get_child(0) as AudioStreamPlayer).stop()
	backend.tick(0.016)
	assert_eq(finished, [3] as Array[int])
	assert_eq(backend.active_count(), 0)


func test_the_muffle_reaches_the_bus() -> void:
	var backend: NativeAudioBackend = NativeAudioBackend.new(_host)
	var bus: int = AudioServer.get_bus_index(&"Music")
	var slot: int = AudioBusSetup.muffle_index(bus)
	backend.set_bus_muffle(&"Music", 1000.0)
	assert_true(AudioServer.is_bus_effect_enabled(bus, slot))
	backend.set_bus_muffle(&"Music", AudioBusSetup.LOWPASS_OPEN_HZ)
	assert_false(AudioServer.is_bus_effect_enabled(bus, slot))


func test_the_director_autoload_plays_a_registered_event() -> void:
	var director: Node = _tree.root.get_node("AudioDirector")
	var def: AudioEventDefinition = AudioEventDefinition.new()
	def.event_id = &"test_blip"
	def.streams.append(_stream())
	assert_true(director.call("register_event", def))
	var handle: int = int(director.call("post", &"test_blip"))
	assert_ne(handle, AudioDirectorCore.INVALID_HANDLE)
	assert_true(bool(director.call("is_playing", handle)))
	director.call("stop", handle)
	assert_false(bool(director.call("is_playing", handle)))
	GameLog.mute(&"audio")
	assert_eq(int(director.call("post", &"no_such_event")), AudioDirectorCore.INVALID_HANDLE)
	GameLog.mute(&"audio", false)
