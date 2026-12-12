class_name AudioDirectorCore
extends RefCounted
# The logic of the AudioDirector (technical design §10.2), free of the scene
# tree: event lookup, instance limits, cooldowns, stream choice, parameters
# with their curves, states, and the bus low-pass. It tells an AudioBackend
# what to play. The AudioDirector autoload is a thin wrapper around it.
#
# Handles are ints; INVALID_HANDLE (0) means "nothing is playing". Time comes
# from tick(), in real seconds, so cooldowns do not stretch with slow motion.

signal voice_started(handle: int, event_id: StringName)
signal voice_ended(handle: int, event_id: StringName)
signal state_changed(group: StringName, state: StringName)

const INVALID_HANDLE: int = 0


class Voice extends RefCounted:
	var handle: int = 0
	var def: AudioEventDefinition = null
	# Parameters set on this voice alone; they win over the global ones.
	var params: Dictionary = {}
	# The random pitch factor rolled when the voice started.
	var pitch_roll: float = 1.0


var now: float = 0.0

var _backend: AudioBackend
var _rng: RandomNumberGenerator
var _events: Dictionary = {}
var _voices: Dictionary = {}
var _params: Dictionary = {}
var _states: Dictionary = {}
var _last_start: Dictionary = {}
var _last_stream: Dictionary = {}
var _muffle_sent: Dictionary = {}
# Bus -> cutoff a presentation mode asks for (S5.8); the lowest of these and
# the voices' cutoffs wins.
var _muffle_floors: Dictionary = {}
var _unknown_reported: Dictionary = {}
var _next_handle: int = 1


# rng is for presentation randomness only (stream and pitch choice); pass a
# seeded one in tests.
func _init(backend: AudioBackend, rng: RandomNumberGenerator = null) -> void:
	_backend = backend
	_rng = rng if rng != null else RandomNumberGenerator.new()
	_backend.voice_finished.connect(_on_voice_finished)


# Events

# Adds or replaces an event. Returns false (and registers nothing) when the
# definition does not validate.
func register(def: AudioEventDefinition) -> bool:
	if def == null:
		return false
	var errors: PackedStringArray = def.validate()
	if not errors.is_empty():
		GameLog.warn(&"audio", "event not registered: " + "; ".join(errors))
		return false
	_events[def.event_id] = def
	return true


func has_event(event_id: StringName) -> bool:
	return _events.has(event_id)


func event_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for key: Variant in _events.keys():
		ids.append(key as StringName)
	return ids


# Playing

# Starts an event. emitter is a Node3D (followed while it lives), a Vector3 or
# null; params are set on this voice alone. Returns INVALID_HANDLE when the
# event is unknown, cooling down, over its instance limit, or the backend
# had no free voice.
func post(event_id: StringName, emitter: Variant = null, params: Dictionary = {}) -> int:
	var def: AudioEventDefinition = _events.get(event_id) as AudioEventDefinition
	if def == null:
		if not _unknown_reported.has(event_id):
			_unknown_reported[event_id] = true
			GameLog.warn(&"audio", "unknown audio event %s" % event_id)
		return INVALID_HANDLE
	if def.cooldown > 0.0 and _last_start.has(event_id):
		var since: float = now - float(_last_start[event_id])
		if since < def.cooldown:
			return INVALID_HANDLE
	if def.max_instances > 0 and playing_count(event_id) >= def.max_instances:
		if def.limit_mode == AudioEventDefinition.LimitMode.DROP_NEW:
			return INVALID_HANDLE
		stop(_oldest_of(event_id))
	var voice: Voice = Voice.new()
	voice.handle = _next_handle
	voice.def = def
	for key: Variant in params.keys():
		voice.params[StringName(str(key))] = float(params[key])
	voice.pitch_roll = 1.0 + _rng.randf_range(-def.pitch_variation, def.pitch_variation)
	var mix: Vector2 = _mix_of(voice)
	var stream: AudioStream = def.streams[_pick_stream(def)]
	if not _backend.start_voice(voice.handle, stream, def.bus, mix.x, mix.y, emitter, def.spatial, def.max_distance):
		return INVALID_HANDLE
	_next_handle += 1
	_voices[voice.handle] = voice
	_last_start[event_id] = now
	voice_started.emit(voice.handle, event_id)
	_refresh_muffles()
	return voice.handle


# Stops a voice now, or fades it out over fade seconds. The voice stops
# counting as playing at once, so a replacement can start. Unknown handles
# are ignored.
func stop(handle: int, fade: float = 0.0) -> void:
	var voice: Voice = _voices.get(handle) as Voice
	if voice == null:
		return
	_voices.erase(handle)
	_backend.stop_voice(handle, fade)
	voice_ended.emit(handle, voice.def.event_id)
	_refresh_muffles()


func stop_all(fade: float = 0.0) -> void:
	for key: Variant in _voices.keys():
		stop(int(key), fade)


func is_playing(handle: int) -> bool:
	return _voices.has(handle)


# How many voices of an event are playing.
func playing_count(event_id: StringName) -> int:
	var count: int = 0
	for key: Variant in _voices.keys():
		var voice: Voice = _voices[key] as Voice
		if voice.def.event_id == event_id:
			count += 1
	return count


# Parameters

# A global parameter: every voice bound to it follows, including voices that
# start later.
func set_param(param: StringName, value: float) -> void:
	if _params.has(param) and is_equal_approx(float(_params[param]), value):
		return
	_params[param] = value
	for key: Variant in _voices.keys():
		_push(_voices[key] as Voice)
	_refresh_muffles()


func get_param(param: StringName, fallback: float = 0.0) -> float:
	return float(_params.get(param, fallback))


# A parameter on one voice, which wins over the global value. False when the
# voice is not playing.
func set_param_on(handle: int, param: StringName, value: float) -> bool:
	var voice: Voice = _voices.get(handle) as Voice
	if voice == null:
		return false
	voice.params[param] = value
	_push(voice)
	_refresh_muffles()
	return true


# States

# A named state of a group (for example "music_mode" = "boss"). The director
# only keeps and announces it; music (S4.4) and mixing code listen.
func set_state(group: StringName, state: StringName) -> void:
	if _states.get(group, &"") == state:
		return
	_states[group] = state
	state_changed.emit(group, state)


func get_state(group: StringName) -> StringName:
	return _states.get(group, &"") as StringName


# Time

func tick(dt: float) -> void:
	now += dt
	_backend.tick(dt)


# What a voice currently sounds like: x = volume in dB, y = pitch scale.
func mix_of(handle: int) -> Vector2:
	var voice: Voice = _voices.get(handle) as Voice
	if voice == null:
		return Vector2.ZERO
	return _mix_of(voice)


func _on_voice_finished(handle: int) -> void:
	var voice: Voice = _voices.get(handle) as Voice
	if voice == null:
		return
	_voices.erase(handle)
	voice_ended.emit(handle, voice.def.event_id)
	_refresh_muffles()


func _value_of(voice: Voice, b: AudioParamBinding) -> float:
	if voice.params.has(b.param):
		return float(voice.params[b.param])
	if _params.has(b.param):
		return float(_params[b.param])
	return b.default_value


func _mix_of(voice: Voice) -> Vector2:
	var volume: float = voice.def.volume_db
	var pitch: float = voice.def.base_pitch * voice.pitch_roll
	for b: AudioParamBinding in voice.def.bindings:
		match b.target:
			AudioParamBinding.Target.VOLUME_DB:
				volume += b.evaluate(_value_of(voice, b))
			AudioParamBinding.Target.PITCH:
				pitch *= b.evaluate(_value_of(voice, b))
	return Vector2(volume, pitch)


func _push(voice: Voice) -> void:
	var mix: Vector2 = _mix_of(voice)
	_backend.update_voice(voice.handle, mix.x, mix.y)


# Sets the low-pass cutoffs presentation modes ask for (bus name -> Hz),
# replacing the earlier set; an empty dictionary lets every bus open again
# (unless a voice's own binding still muffles it).
func set_muffle_floors(floors: Dictionary) -> void:
	var next: Dictionary = {}
	for key: Variant in floors.keys():
		var hz: float = float(floors[key])
		if hz < AudioBusSetup.LOWPASS_OPEN_HZ:
			next[StringName(str(key))] = clampf(hz, AudioBusSetup.LOWPASS_FLOOR_HZ, AudioBusSetup.LOWPASS_OPEN_HZ)
	if next == _muffle_floors:
		return
	_muffle_floors = next
	_refresh_muffles()


# Each Muffle bus follows the lowest cutoff any of its playing voices (or a
# presentation mode) asks for, and opens again when none does.
func _refresh_muffles() -> void:
	var wanted: Dictionary = _muffle_floors.duplicate()
	for key: Variant in _voices.keys():
		var voice: Voice = _voices[key] as Voice
		for b: AudioParamBinding in voice.def.bindings:
			if b.target != AudioParamBinding.Target.LOWPASS_HZ:
				continue
			var cutoff: float = b.evaluate(_value_of(voice, b))
			var bus: StringName = voice.def.bus
			wanted[bus] = minf(float(wanted.get(bus, AudioBusSetup.LOWPASS_OPEN_HZ)), cutoff)
	for bus_key: Variant in wanted.keys():
		_send_muffle(bus_key as StringName, float(wanted[bus_key]))
	for sent_key: Variant in _muffle_sent.keys():
		if not wanted.has(sent_key):
			_send_muffle(sent_key as StringName, AudioBusSetup.LOWPASS_OPEN_HZ)


func _send_muffle(bus: StringName, cutoff: float) -> void:
	var before: float = float(_muffle_sent.get(bus, AudioBusSetup.LOWPASS_OPEN_HZ))
	if absf(before - cutoff) < 0.5:
		return
	_backend.set_bus_muffle(bus, cutoff)
	if cutoff >= AudioBusSetup.LOWPASS_OPEN_HZ:
		_muffle_sent.erase(bus)
	else:
		_muffle_sent[bus] = cutoff


func _pick_stream(def: AudioEventDefinition) -> int:
	var count: int = def.streams.size()
	if count == 1:
		return 0
	var index: int = _rng.randi_range(0, count - 1)
	if _last_stream.has(def.event_id) and index == int(_last_stream[def.event_id]):
		index = (index + 1 + _rng.randi_range(0, count - 2)) % count
	_last_stream[def.event_id] = index
	return index


func _oldest_of(event_id: StringName) -> int:
	var oldest: int = INVALID_HANDLE
	for key: Variant in _voices.keys():
		var voice: Voice = _voices[key] as Voice
		if voice.def.event_id == event_id and (oldest == INVALID_HANDLE or voice.handle < oldest):
			oldest = voice.handle
	return oldest
