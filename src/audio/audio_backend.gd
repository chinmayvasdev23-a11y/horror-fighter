class_name AudioBackend
extends RefCounted
# What the AudioDirector needs from a sound engine (technical design §10.2).
# NativeAudioBackend plays through Godot's own players; NullAudioBackend
# records calls for tests. A Wwise or FMOD backend would implement the same
# methods (D-21). The director decides what plays, with which volume and
# pitch; the backend only plays it.

# Emitted when a voice ended by itself or after a fade (not for a hard stop).
signal voice_finished(handle: int)


# Starts one voice. emitter is a Node3D, a Vector3 or null; it matters only
# when spatial is true. Returns false when no voice could be started.
func start_voice(_handle: int, _stream: AudioStream, _bus: StringName, _volume_db: float, _pitch: float, _emitter: Variant, _spatial: bool, _max_distance: float) -> bool:
	return false


func update_voice(_handle: int, _volume_db: float, _pitch: float) -> void:
	pass


# Stops a voice at once (fade = 0) or fades it out over fade seconds.
func stop_voice(_handle: int, _fade: float) -> void:
	pass


# Sets the Muffle low-pass of a bus; a cutoff at or above
# AudioBusSetup.LOWPASS_OPEN_HZ switches it off.
func set_bus_muffle(_bus: StringName, _cutoff_hz: float) -> void:
	pass


# Called every frame with real seconds.
func tick(_dt: float) -> void:
	pass


func active_count() -> int:
	return 0
