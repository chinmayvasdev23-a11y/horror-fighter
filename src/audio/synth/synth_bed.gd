class_name SynthBed
extends Node
# The five synthesised placeholder sounds (technical design §10.2) as one
# node: heartbeat, drone, Shepard-Risset riser and whispers on the Dread bus,
# wind on the Ambience bus. Each frame it copies the SynthParams values from
# the AudioDirector into the sources, so the Dread Director (S4.1) only has to
# call AudioDirector.set_param(). Every gain starts at 0: until something
# raises one, the bed is silent.
#
# The bed is not an autoload; the scene that wants the sounds adds one, calls
# start(), and calls stop() when it leaves.

# director parameter -> source parameter, per source.
const HEARTBEAT_MAP := {SynthParams.HEARTBEAT_GAIN: &"gain", SynthParams.HEARTBEAT_RATE: &"rate"}
const DRONE_MAP := {SynthParams.DRONE_GAIN: &"gain", SynthParams.DRONE_DEPTH: &"depth"}
const RISER_MAP := {SynthParams.RISER_GAIN: &"gain", SynthParams.RISER_SPEED: &"speed"}
const WIND_MAP := {SynthParams.WIND_GAIN: &"gain", SynthParams.WIND_AMOUNT: &"amount"}
const WHISPER_MAP := {SynthParams.WHISPER_GAIN: &"gain", SynthParams.WHISPER_DENSITY: &"density"}

# Where parameters come from; defaults to the AudioDirector's core in _ready().
var params: AudioDirectorCore = null
var seed_value: int = 20260211
var mix_rate: float = SynthSource.DEFAULT_MIX_RATE

var heartbeat: HeartbeatSynth = null
var drone: DroneSynth = null
var riser: RiserSynth = null
var wind: WindSynth = null
var whisper: WhisperSynth = null

var _players: Array[SynthVoicePlayer] = []
var _maps: Array[Dictionary] = []
var _sources: Array[SynthSource] = []


func _ready() -> void:
	if params == null:
		params = AudioDirector.core
	build()


# Creates the sources and their players (once).
func build() -> void:
	if not _players.is_empty():
		return
	AudioBusSetup.ensure()
	heartbeat = HeartbeatSynth.new(mix_rate, seed_value)
	drone = DroneSynth.new(mix_rate, seed_value + 1)
	riser = RiserSynth.new(mix_rate, seed_value + 2)
	wind = WindSynth.new(mix_rate, seed_value + 3)
	whisper = WhisperSynth.new(mix_rate, seed_value + 4)
	_add(heartbeat, &"Dread", HEARTBEAT_MAP)
	_add(drone, &"Dread", DRONE_MAP)
	_add(riser, &"Dread", RISER_MAP)
	_add(whisper, &"Dread", WHISPER_MAP)
	_add(wind, &"Ambience", WIND_MAP)


func start() -> void:
	build()
	_copy_params()
	for p: SynthVoicePlayer in _players:
		p.start()


func stop() -> void:
	for p: SynthVoicePlayer in _players:
		p.stop()


func players() -> Array[SynthVoicePlayer]:
	return _players


# Copies the director's values into the sources now (also done every frame).
func update_params() -> void:
	_copy_params()


func _add(src: SynthSource, bus: StringName, map: Dictionary) -> void:
	var p: SynthVoicePlayer = SynthVoicePlayer.new()
	add_child(p)
	p.setup(src, bus)
	_players.append(p)
	_sources.append(src)
	_maps.append(map)


func _process(_delta: float) -> void:
	_copy_params()


func _copy_params() -> void:
	if params == null:
		return
	for i: int in _sources.size():
		var src: SynthSource = _sources[i]
		var map: Dictionary = _maps[i]
		for key: Variant in map.keys():
			var director_name: StringName = key as StringName
			var source_name: StringName = map[key] as StringName
			src.set_param(source_name, params.get_param(director_name, src.get_param(source_name)))
