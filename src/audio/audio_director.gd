extends Node
# Autoload "AudioDirector": the one place the game asks for sound (technical
# design §10.2, D-21). The names map one-to-one onto Wwise events, RTPCs and
# states, so a middleware backend can replace the native one later.
#
#   var handle: int = AudioDirector.post(&"hit_heavy", boss_node)
#   AudioDirector.set_param(&"tension", 0.7)       # every bound voice follows
#   AudioDirector.set_param_on(handle, &"hp", 0.2) # one voice
#   AudioDirector.set_state(&"music_mode", &"boss")
#   AudioDirector.stop(handle, 0.5)                # fade out over half a second
#
# Events come from AudioEventDefinition resources: the .tres files in
# res://content/audio/events are loaded at start-up, and code may add more
# with register_event(). The logic lives in AudioDirectorCore.

signal state_changed(group: StringName, state: StringName)
signal voice_started(handle: int, event_id: StringName)
signal voice_ended(handle: int, event_id: StringName)

const EVENT_DIR: String = "res://content/audio/events"
# One frame never advances cooldowns by more than this (a stall, a breakpoint).
const MAX_STEP: float = 0.25
const INVALID_HANDLE: int = AudioDirectorCore.INVALID_HANDLE

var core: AudioDirectorCore

var _last_usec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioBusSetup.ensure():
		# Buses added now missed the volumes SettingsService applied earlier.
		SettingsService.apply_all()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	core = AudioDirectorCore.new(NativeAudioBackend.new(self), rng)
	core.voice_started.connect(_on_voice_started)
	core.voice_ended.connect(_on_voice_ended)
	core.state_changed.connect(_on_state_changed)
	_last_usec = Time.get_ticks_usec()
	var loaded: int = load_events(EVENT_DIR)
	GameLog.debug(&"audio", "audio director ready, %d event(s)" % loaded)


func post(event_id: StringName, emitter: Variant = null, params: Dictionary = {}) -> int:
	return core.post(event_id, emitter, params)


func set_param(param: StringName, value: float) -> void:
	core.set_param(param, value)


func set_param_on(handle: int, param: StringName, value: float) -> bool:
	return core.set_param_on(handle, param, value)


func set_state(group: StringName, state: StringName) -> void:
	core.set_state(group, state)


func get_state(group: StringName) -> StringName:
	return core.get_state(group)


# Low-pass cutoffs asked for by presentation modes (S5.8): bus name -> Hz.
func set_muffle_floors(floors: Dictionary) -> void:
	core.set_muffle_floors(floors)


func stop(handle: int, fade: float = 0.0) -> void:
	core.stop(handle, fade)


func stop_all(fade: float = 0.0) -> void:
	core.stop_all(fade)


func is_playing(handle: int) -> bool:
	return core.is_playing(handle)


func register_event(def: AudioEventDefinition) -> bool:
	return core.register(def)


# Registers every AudioEventDefinition .tres in a folder; returns how many
# were accepted. A missing folder is fine (no events authored yet).
func load_events(dir_path: String) -> int:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return 0
	var count: int = 0
	for file: String in dir.get_files():
		# Exported projects list resources as "name.tres.remap".
		var res_name: String = file.trim_suffix(".remap")
		if not res_name.ends_with(".tres"):
			continue
		var def: AudioEventDefinition = load(dir_path.path_join(res_name)) as AudioEventDefinition
		if def != null and core.register(def):
			count += 1
	return count


func _process(_delta: float) -> void:
	var usec: int = Time.get_ticks_usec()
	var real_dt: float = float(usec - _last_usec) / 1000000.0
	_last_usec = usec
	core.tick(minf(real_dt, MAX_STEP))


func _on_voice_started(handle: int, event_id: StringName) -> void:
	voice_started.emit(handle, event_id)


func _on_voice_ended(handle: int, event_id: StringName) -> void:
	voice_ended.emit(handle, event_id)


func _on_state_changed(group: StringName, state: StringName) -> void:
	state_changed.emit(group, state)
