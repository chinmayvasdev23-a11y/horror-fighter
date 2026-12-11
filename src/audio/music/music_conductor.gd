class_name MusicConductor
extends RefCounted
# The logic of the music (technical design §10.2), free of the scene tree: a
# clock in bars, the smoothed music intensity, which section plays, and the
# gain of every stem. MusicPlayer asks it what to set and sets it.
#
# Intensity rises over intensity_rise_seconds and falls over
# intensity_fall_seconds, so a hit's spike does not make the stems flicker.
# A section request waits for the next bar line, then the sections crossfade
# over crossfade_seconds (equal power: gain is the square root of the weight).
# Time is real seconds from tick(); the music never follows hit-stop or slow
# motion.

# A section started playing its fade-in (on a bar line).
signal section_changed(section_id: StringName)
# A bar line passed; bar counts from 1 for the first line after start().
signal bar_started(bar: int)
# stop() finished fading out.
signal faded_out

# Reported for a stem that is silent.
const SILENT_DB: float = -80.0
# Below this linear gain a stem counts as silent.
const SILENT_GAIN: float = 0.0001

var track: MusicTrackDefinition
# Seconds since start().
var time: float = 0.0
# The intensity the stems follow (smoothed), and the one asked for.
var intensity: float = 0.0
var target_intensity: float = 0.0
var current_section: StringName = &""
var pending_section: StringName = &""

var _running: bool = false
var _bar: int = 0
var _weights: Dictionary = {}
var _master: float = 1.0
var _master_target: float = 1.0
var _master_seconds: float = 1.0


func _init(definition: MusicTrackDefinition) -> void:
	track = definition


func is_running() -> bool:
	return _running


func bar() -> int:
	return _bar


# Starts the clock at section_id (the first section when the id is unknown or
# empty). The intensity starts at its target, with no fade. False when the
# track has no sections.
func start(section_id: StringName = &"") -> bool:
	var ids: Array[StringName] = track.section_ids()
	if ids.is_empty():
		return false
	var first: StringName = section_id if ids.has(section_id) else ids[0]
	time = 0.0
	_bar = 0
	current_section = first
	pending_section = &""
	intensity = target_intensity
	_weights.clear()
	for id: StringName in ids:
		_weights[id] = 1.0 if id == first else 0.0
	_master = 1.0
	_master_target = 1.0
	_running = true
	return true


# Fades everything out over fade seconds, then emits faded_out and stops the
# clock. start() begins again.
func stop(fade: float = 1.0) -> void:
	if not _running:
		return
	_master_target = 0.0
	_master_seconds = maxf(fade, 0.0)
	if _master_seconds <= 0.0:
		_finish_fade()


func set_intensity(value: float) -> void:
	target_intensity = clampf(value, 0.0, 1.0)


# Asks for a section; it starts at the next bar line. Asking for the playing
# section cancels a pending change. False for an id the track does not have.
func request_section(section_id: StringName) -> bool:
	if track.section(section_id) == null:
		return false
	pending_section = &"" if section_id == current_section else section_id
	return true


func tick(dt: float) -> void:
	if not _running or dt <= 0.0:
		return
	var bar_len: float = track.bar_seconds()
	var bars_before: int = int(floorf(time / bar_len))
	time += dt
	var bars_after: int = int(floorf(time / bar_len))
	# A crossfade only runs for the part of this step after the bar line.
	var fade_dt: float = dt
	for _i: int in range(bars_before, bars_after):
		_bar += 1
		if pending_section != &"":
			current_section = pending_section
			pending_section = &""
			fade_dt = time - float(bars_after) * bar_len
			section_changed.emit(current_section)
		bar_started.emit(_bar)
	_move_intensity(dt)
	var step: float = fade_dt / track.crossfade_seconds
	for key: Variant in _weights.keys():
		var id: StringName = key as StringName
		var goal: float = 1.0 if id == current_section else 0.0
		_weights[id] = move_toward(float(_weights[id]), goal, step)
	if _master != _master_target:
		_master = move_toward(_master, _master_target, dt / _master_seconds if _master_seconds > 0.0 else 1.0)
		if _master_target <= 0.0 and _master <= 0.0:
			_finish_fade()


# Linear weight of a section (0 to 1) in the crossfade, before the master fade.
func section_weight(section_id: StringName) -> float:
	return float(_weights.get(section_id, 0.0))


# Linear gain of a section's whole mix, equal power.
func section_gain(section_id: StringName) -> float:
	return sqrt(section_weight(section_id)) * _master


# Linear gain of one stem as it should be heard: section times stem.
func layer_gain(section_id: StringName, layer_id: StringName) -> float:
	var sec: MusicSectionDefinition = track.section(section_id)
	if sec == null:
		return 0.0
	var l: MusicLayerDefinition = sec.layer(layer_id)
	if l == null:
		return 0.0
	return section_gain(section_id) * l.gain_at(intensity) * db_to_linear(l.max_db)


func layer_db(section_id: StringName, layer_id: StringName) -> float:
	var g: float = layer_gain(section_id, layer_id)
	return SILENT_DB if g <= SILENT_GAIN else maxf(linear_to_db(g), SILENT_DB)


func _move_intensity(dt: float) -> void:
	if intensity == target_intensity:
		return
	var seconds: float = track.intensity_rise_seconds if target_intensity > intensity else track.intensity_fall_seconds
	intensity = move_toward(intensity, target_intensity, dt / seconds)


func _finish_fade() -> void:
	_master = 0.0
	_running = false
	faded_out.emit()
