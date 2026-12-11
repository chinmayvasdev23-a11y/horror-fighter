class_name NullAudioBackend
extends AudioBackend
# Plays nothing and remembers what it was asked to do. Used by tests, and by
# the director when there is no audio device to play on.

# One Dictionary per start_voice call: handle, stream, bus, volume_db, pitch,
# emitter, spatial, max_distance.
var started: Array[Dictionary] = []
# Per handle: the last volume_db and pitch it was given.
var levels: Dictionary = {}
# Handles stopped, with the fade asked for: [handle, fade].
var stopped: Array[Array] = []
# Bus name -> the last cutoff it was given.
var muffles: Dictionary = {}
# Set to refuse the next start_voice (a full pool).
var refuse_starts: bool = false

var _active: Dictionary = {}


func start_voice(handle: int, stream: AudioStream, bus: StringName, volume_db: float, pitch: float, emitter: Variant, spatial: bool, max_distance: float) -> bool:
	if refuse_starts:
		return false
	started.append({
		"handle": handle, "stream": stream, "bus": bus, "volume_db": volume_db,
		"pitch": pitch, "emitter": emitter, "spatial": spatial, "max_distance": max_distance,
	})
	levels[handle] = Vector2(volume_db, pitch)
	_active[handle] = true
	return true


func update_voice(handle: int, volume_db: float, pitch: float) -> void:
	if _active.has(handle):
		levels[handle] = Vector2(volume_db, pitch)


func stop_voice(handle: int, fade: float) -> void:
	stopped.append([handle, fade])
	_active.erase(handle)


func set_bus_muffle(bus: StringName, cutoff_hz: float) -> void:
	muffles[bus] = cutoff_hz


func active_count() -> int:
	return _active.size()


# Test helper: the sound ended by itself.
func finish(handle: int) -> void:
	if _active.erase(handle):
		voice_finished.emit(handle)


# The volume_db and pitch last given to a voice.
func level_of(handle: int) -> Vector2:
	return levels.get(handle, Vector2.ZERO)
