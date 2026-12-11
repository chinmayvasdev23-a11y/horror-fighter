class_name SynthVoicePlayer
extends Node
# Plays one SynthSource through an AudioStreamPlayer with an
# AudioStreamGenerator. Each frame it tops the generator's buffer up to
# LEAD_SECONDS ahead (at most MAX_CHUNK_SECONDS of synthesis per frame, so one
# slow frame cannot spend long in GDScript), using real buffer state rather
# than the frame time, so slow motion and hit-stop do not starve it.
#
# If the buffer runs dry (a long stall) the player counts an underrun, and if
# the player has stopped for any reason it is started again on the next pump.
# Godot's generator is documented to need a playing AudioStreamPlayer and to
# be filled from get_stream_playback(); a playback fetched before play() is
# not valid after a restart, so it is fetched again each time.

signal restarted

const BUFFER_SECONDS: float = 0.5
const LEAD_SECONDS: float = 0.25
const MAX_CHUNK_SECONDS: float = 0.12

var source: SynthSource = null
var player: AudioStreamPlayer = null
# Times play() had to be called again after the first start.
var restart_count: int = 0
# Times the buffer was found empty while the sound was wanted.
var underrun_count: int = 0
# Frames pushed in all.
var frames_pushed: int = 0

var _playback: AudioStreamGeneratorPlayback = null
var _wanted: bool = false
var _capacity: int = 0
var _has_started: bool = false


func setup(src: SynthSource, bus: StringName) -> void:
	source = src
	player = AudioStreamPlayer.new()
	var generator: AudioStreamGenerator = AudioStreamGenerator.new()
	generator.mix_rate = src.mix_rate
	generator.buffer_length = BUFFER_SECONDS
	player.stream = generator
	player.bus = bus
	add_child(player)
	process_mode = Node.PROCESS_MODE_ALWAYS


# Starts the sound with the buffer filled to the lead (a few chunks, once).
func start() -> void:
	_wanted = true
	for i: int in 4:
		if pump() == 0:
			break


func stop() -> void:
	_wanted = false
	if player != null:
		player.stop()
	_playback = null


func is_wanted() -> bool:
	return _wanted


# Frames queued in the generator and not yet played.
func queued_frames() -> int:
	if _playback == null:
		return 0
	return maxi(_capacity - _playback.get_frames_available(), 0)


func _process(_delta: float) -> void:
	if _wanted:
		pump()


# Tops the buffer up; returns the number of frames pushed. Public so tests can
# drive it without a running frame loop.
func pump() -> int:
	if source == null or player == null or not player.is_inside_tree():
		return 0
	if not player.playing or _playback == null:
		_restart()
		if _playback == null:
			return 0
	var available: int = _playback.get_frames_available()
	var queued: int = maxi(_capacity - available, 0)
	if queued == 0 and frames_pushed > 0:
		underrun_count += 1
	var lead_frames: int = int(LEAD_SECONDS * source.mix_rate)
	var want: int = lead_frames - queued
	if want <= 0:
		return 0
	want = mini(want, mini(int(MAX_CHUNK_SECONDS * source.mix_rate), available))
	if want <= 0:
		return 0
	_playback.push_buffer(source.render(want))
	frames_pushed += want
	return want


func _restart() -> void:
	player.play()
	_playback = player.get_stream_playback() as AudioStreamGeneratorPlayback
	if _playback == null:
		return
	_capacity = _playback.get_frames_available()
	if _has_started:
		restart_count += 1
		restarted.emit()
	_has_started = true
