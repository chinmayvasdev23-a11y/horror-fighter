class_name MusicPlayer
extends Node
# Plays a MusicTrackDefinition (technical design §10.2, S4.4). Each section
# is one AudioStreamSynchronized (its stems as layers) on its own
# AudioStreamPlayer; all sections are started in the same frame and loop side
# by side, so a change of section is a crossfade on a bar line and nothing
# ever seeks. This is the "stem player" way of doing phase sections: the
# native AudioStreamInteractive has no signal when a clip ends (A1), and
# AudioStreamPlayer.get_playback_position can lag, so the bar clock is a
# stopwatch in the MusicConductor, not a read of the players.
#
# It follows the AudioDirector: the parameter MusicParams.INTENSITY sets how
# many stems are heard, the state group MusicParams.SECTION_GROUP picks the
# section. The scene that wants music adds a MusicPlayer, calls setup() and
# start(), and stop() when the fight ends. Nothing sets the parameter until
# the Dread Director (S4.1) exists, so until then the intensity stays at 0.

# One frame never advances the clock by more than this (a stall, a breakpoint).
const MAX_STEP: float = 0.25
# A stem level is only sent to the engine when it moved by this many dB.
const DB_STEP: float = 0.05

signal section_changed(section_id: StringName)

# Where parameters and states come from; defaults to the AudioDirector's core.
var params: AudioDirectorCore = null
var bus: StringName = &"Music"
var conductor: MusicConductor = null

var _track: MusicTrackDefinition = null
var _players: Dictionary = {}
var _syncs: Dictionary = {}
var _indexes: Dictionary = {}
var _sent_db: Dictionary = {}
var _last_usec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	if params == null:
		params = AudioDirector.core


# Builds the players for a track (once). False, and nothing built, when the
# track does not validate.
func setup(definition: MusicTrackDefinition) -> bool:
	if _track != null:
		return true
	var errors: PackedStringArray = definition.validate()
	if not errors.is_empty():
		GameLog.warn(&"audio", "music track not played: " + "; ".join(errors))
		return false
	AudioBusSetup.ensure()
	_track = definition
	conductor = MusicConductor.new(definition)
	conductor.section_changed.connect(_on_section_changed)
	conductor.faded_out.connect(_on_faded_out)
	for sec: MusicSectionDefinition in definition.sections:
		var sync: AudioStreamSynchronized = AudioStreamSynchronized.new()
		sync.stream_count = sec.layers.size()
		var indexes: Dictionary = {}
		for i: int in sec.layers.size():
			sync.set_sync_stream(i, sec.layers[i].stream)
			sync.set_sync_stream_volume(i, MusicConductor.SILENT_DB)
			indexes[sec.layers[i].layer_id] = i
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.stream = sync
		player.bus = bus
		add_child(player)
		_players[sec.section_id] = player
		_syncs[sec.section_id] = sync
		_indexes[sec.section_id] = indexes
	return true


# Starts the music at section_id; when empty, at the section the director's
# state names, else the track's first. The parameter's current value is the
# starting intensity.
func start(section_id: StringName = &"") -> bool:
	if conductor == null or not is_inside_tree():
		return false
	if params == null:
		params = AudioDirector.core
	var wanted: StringName = section_id
	if wanted == &"":
		wanted = params.get_state(MusicParams.SECTION_GROUP)
	conductor.set_intensity(params.get_param(MusicParams.INTENSITY, 0.0))
	if not conductor.start(wanted):
		return false
	_sent_db.clear()
	_apply_levels()
	for key: Variant in _players.keys():
		(_players[key] as AudioStreamPlayer).play()
	if not params.state_changed.is_connected(_on_state_changed):
		params.state_changed.connect(_on_state_changed)
	_last_usec = Time.get_ticks_usec()
	set_process(true)
	return true


# Fades out over fade seconds and stops the players.
func stop(fade: float = 1.0) -> void:
	if conductor != null:
		conductor.stop(fade)


func is_playing() -> bool:
	return conductor != null and conductor.is_running()


func player_of(section_id: StringName) -> AudioStreamPlayer:
	return _players.get(section_id) as AudioStreamPlayer


func sync_of(section_id: StringName) -> AudioStreamSynchronized:
	return _syncs.get(section_id) as AudioStreamSynchronized


# Index of a stem inside its section's AudioStreamSynchronized; -1 if unknown.
func index_of(section_id: StringName, layer_id: StringName) -> int:
	var indexes: Dictionary = _indexes.get(section_id, {}) as Dictionary
	return int(indexes.get(layer_id, -1))


# Moves the clock by dt seconds and updates the levels; _process calls it with
# real time. Public so a test can step the music without waiting.
func advance(dt: float) -> void:
	if conductor == null or not conductor.is_running():
		return
	if params != null:
		conductor.set_intensity(params.get_param(MusicParams.INTENSITY, conductor.target_intensity))
	conductor.tick(dt)
	_apply_levels()


func _process(_delta: float) -> void:
	var usec: int = Time.get_ticks_usec()
	var real_dt: float = float(usec - _last_usec) / 1000000.0
	_last_usec = usec
	advance(minf(real_dt, MAX_STEP))


func _exit_tree() -> void:
	if params != null and params.state_changed.is_connected(_on_state_changed):
		params.state_changed.disconnect(_on_state_changed)


func _apply_levels() -> void:
	for sec: MusicSectionDefinition in _track.sections:
		var sync: AudioStreamSynchronized = _syncs[sec.section_id] as AudioStreamSynchronized
		for i: int in sec.layers.size():
			var db: float = conductor.layer_db(sec.section_id, sec.layers[i].layer_id)
			var key: String = "%s/%d" % [sec.section_id, i]
			if _sent_db.has(key) and absf(float(_sent_db[key]) - db) < DB_STEP and (db > MusicConductor.SILENT_DB) == (float(_sent_db[key]) > MusicConductor.SILENT_DB):
				continue
			_sent_db[key] = db
			sync.set_sync_stream_volume(i, db)


func _on_state_changed(group: StringName, state: StringName) -> void:
	if group == MusicParams.SECTION_GROUP and conductor != null:
		conductor.request_section(state)


func _on_section_changed(section_id: StringName) -> void:
	section_changed.emit(section_id)


func _on_faded_out() -> void:
	set_process(false)
	for key: Variant in _players.keys():
		(_players[key] as AudioStreamPlayer).stop()
	if params != null and params.state_changed.is_connected(_on_state_changed):
		params.state_changed.disconnect(_on_state_changed)
