class_name HeartbeatSynth
extends SynthSource
# A "lub-dub" heartbeat: two low thumps per beat, each a sine with a fast pitch
# drop and an exponential decay. The rate follows the "rate" parameter (beats
# per minute) but a new rate starts with the next beat, so the period never
# jumps in the middle of one.
#
# Parameters: gain, rate (bpm; the Dread Director sets it from tension and the
# player's HP).

const LUB_HZ: float = 54.0
const DUB_HZ: float = 44.0
const LUB_DECAY: float = 0.085
const DUB_DECAY: float = 0.075
const DUB_LEVEL: float = 0.7
const ATTACK: float = 0.004
const MIN_RATE: float = 30.0
const MAX_RATE: float = 220.0

# Seconds since the current beat began, and its length.
var _t: float = 0.0
var _period: float = 1.0
var _lub_phase: float = 0.0
var _dub_phase: float = 0.0
var _beats: int = 0
var _started: bool = false


func param_defaults() -> Dictionary:
	return {&"gain": 0.0, &"rate": 60.0}


# How many beats have begun.
func beats_started() -> int:
	return _beats


# Seconds from the start of a beat to the start of its second thump.
func dub_offset() -> float:
	return minf(0.30, _period * 0.35)


func _begin_beat() -> void:
	_t = 0.0
	_period = 60.0 / clampf(get_param(&"rate"), MIN_RATE, MAX_RATE)
	_lub_phase = 0.0
	_dub_phase = 0.0
	_beats += 1


func _synthesize(frames: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(frames)
	if not _started:
		_started = true
		_begin_beat()
	var dt: float = 1.0 / mix_rate
	for i: int in frames:
		if _t >= _period:
			_begin_beat()
		var dub_start: float = dub_offset()
		var sample: float = 0.0
		var lub_env: float = (1.0 - exp(-_t / ATTACK)) * exp(-_t / LUB_DECAY)
		_lub_phase += TAU * LUB_HZ * (1.0 + 0.6 * exp(-_t * 40.0)) * dt
		sample += sin(_lub_phase) * lub_env
		if _t >= dub_start:
			var td: float = _t - dub_start
			var dub_env: float = (1.0 - exp(-td / ATTACK)) * exp(-td / DUB_DECAY)
			_dub_phase += TAU * DUB_HZ * (1.0 + 0.6 * exp(-td * 40.0)) * dt
			sample += sin(_dub_phase) * dub_env * DUB_LEVEL
		sample = clampf(sample * 0.9, -1.0, 1.0)
		out[i] = Vector2(sample, sample)
		_t += dt
	return out
