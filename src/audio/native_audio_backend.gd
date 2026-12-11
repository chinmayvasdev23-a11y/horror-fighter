class_name NativeAudioBackend
extends AudioBackend
# Plays voices on pooled AudioStreamPlayer and AudioStreamPlayer3D nodes that
# it adds under a host node (the AudioDirector). Players are created on
# demand up to a cap and reused; a voice that cannot get a player is refused,
# never stolen. Voices are polled in tick(): a player that stopped playing
# ended its sound.

const MAX_PLAYERS_2D: int = 24
const MAX_PLAYERS_3D: int = 24
# A fade ends at this volume, where the voice is cut.
const SILENT_DB: float = -60.0


class Voice extends RefCounted:
	var handle: int = 0
	var player: Node = null
	var spatial: bool = false
	# A Node3D to follow, or null.
	var follow: Node3D = null
	var volume_db: float = 0.0
	var fade_total: float = 0.0
	var fade_left: float = 0.0
	var fade_from_db: float = 0.0


var _host: Node
var _voices: Dictionary = {}
var _idle_2d: Array[AudioStreamPlayer] = []
var _idle_3d: Array[AudioStreamPlayer3D] = []
var _made_2d: int = 0
var _made_3d: int = 0


func _init(host: Node) -> void:
	_host = host


func start_voice(handle: int, stream: AudioStream, bus: StringName, volume_db: float, pitch: float, emitter: Variant, spatial: bool, max_distance: float) -> bool:
	if _host == null or not _host.is_inside_tree() or stream == null:
		return false
	var voice: Voice = Voice.new()
	voice.handle = handle
	voice.volume_db = volume_db
	var position: Vector3 = Vector3.ZERO
	if emitter is Node3D and is_instance_valid(emitter):
		voice.follow = emitter as Node3D
		position = voice.follow.global_position
	elif emitter is Vector3:
		position = emitter
	voice.spatial = spatial and (voice.follow != null or emitter is Vector3)
	if voice.spatial:
		var player3: AudioStreamPlayer3D = _take_3d()
		if player3 == null:
			return false
		player3.stream = stream
		player3.bus = bus
		player3.volume_db = volume_db
		player3.pitch_scale = maxf(pitch, 0.01)
		player3.max_distance = max_distance
		player3.global_position = position
		voice.player = player3
		player3.play()
	else:
		var player2: AudioStreamPlayer = _take_2d()
		if player2 == null:
			return false
		player2.stream = stream
		player2.bus = bus
		player2.volume_db = volume_db
		player2.pitch_scale = maxf(pitch, 0.01)
		voice.player = player2
		player2.play()
	_voices[handle] = voice
	return true


func update_voice(handle: int, volume_db: float, pitch: float) -> void:
	var voice: Voice = _voices.get(handle) as Voice
	if voice == null:
		return
	voice.volume_db = volume_db
	if voice.fade_left <= 0.0:
		_set_volume(voice, volume_db)
	_set_pitch(voice, maxf(pitch, 0.01))


func stop_voice(handle: int, fade: float) -> void:
	var voice: Voice = _voices.get(handle) as Voice
	if voice == null:
		return
	if fade <= 0.0:
		_release(voice)
		return
	voice.fade_total = fade
	voice.fade_left = fade
	voice.fade_from_db = voice.volume_db


func set_bus_muffle(bus: StringName, cutoff_hz: float) -> void:
	AudioBusSetup.set_muffle(bus, cutoff_hz)


func tick(dt: float) -> void:
	var ended: Array[Voice] = []
	for key: Variant in _voices.keys():
		var voice: Voice = _voices[key] as Voice
		if voice.follow != null:
			if is_instance_valid(voice.follow):
				(voice.player as AudioStreamPlayer3D).global_position = voice.follow.global_position
			else:
				voice.follow = null
		if voice.fade_left > 0.0:
			voice.fade_left -= dt
			if voice.fade_left <= 0.0:
				ended.append(voice)
				continue
			var t: float = 1.0 - voice.fade_left / voice.fade_total
			_set_volume(voice, lerpf(voice.fade_from_db, SILENT_DB, t))
		elif not _is_playing(voice):
			ended.append(voice)
	for voice: Voice in ended:
		_release(voice)
		voice_finished.emit(voice.handle)


func active_count() -> int:
	return _voices.size()


# How many players exist (busy or idle); for tests.
func player_count() -> int:
	return _made_2d + _made_3d


func _is_playing(voice: Voice) -> bool:
	if voice.spatial:
		return (voice.player as AudioStreamPlayer3D).playing
	return (voice.player as AudioStreamPlayer).playing


func _set_volume(voice: Voice, db: float) -> void:
	if voice.spatial:
		(voice.player as AudioStreamPlayer3D).volume_db = db
	else:
		(voice.player as AudioStreamPlayer).volume_db = db


func _set_pitch(voice: Voice, pitch: float) -> void:
	if voice.spatial:
		(voice.player as AudioStreamPlayer3D).pitch_scale = pitch
	else:
		(voice.player as AudioStreamPlayer).pitch_scale = pitch


func _release(voice: Voice) -> void:
	_voices.erase(voice.handle)
	if voice.spatial:
		var player3: AudioStreamPlayer3D = voice.player as AudioStreamPlayer3D
		player3.stop()
		player3.stream = null
		_idle_3d.append(player3)
	else:
		var player2: AudioStreamPlayer = voice.player as AudioStreamPlayer
		player2.stop()
		player2.stream = null
		_idle_2d.append(player2)


func _take_2d() -> AudioStreamPlayer:
	if not _idle_2d.is_empty():
		return _idle_2d.pop_back()
	if _made_2d >= MAX_PLAYERS_2D:
		return null
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	_host.add_child(player)
	_made_2d += 1
	return player


func _take_3d() -> AudioStreamPlayer3D:
	if not _idle_3d.is_empty():
		return _idle_3d.pop_back()
	if _made_3d >= MAX_PLAYERS_3D:
		return null
	var player: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	_host.add_child(player)
	_made_3d += 1
	return player
