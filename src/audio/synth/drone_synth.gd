class_name DroneSynth
extends SynthSource
# A low drone: a fundamental and two slightly inharmonic partials, with a
# pitch that random-walks. The walk is mean-reverting, so it
# wanders without drifting away, and its reach grows with "depth". A slow
# swell of the level also grows with "depth".
#
# Parameters: gain, depth (0 to 1).

const BASE_HZ: float = 55.0
# The pitch may wander this far (cents) at depth 0 and at depth 1.
const REACH_MIN_CENTS: float = 6.0
const REACH_MAX_CENTS: float = 140.0
# The walk and the oscillators update this often (seconds).
const CONTROL_STEP: float = 0.02
const PARTIAL_RATIOS := [1.0, 2.007, 3.013]
const PARTIAL_LEVELS := [0.55, 0.28, 0.14]

var _cents: float = 0.0
var _control_left: float = 0.0
var _freq_now: float = BASE_HZ
var _phases: Array[float] = [0.0, 0.0, 0.0]
var _lfo: float = 0.0
var _swell: float = 1.0


func param_defaults() -> Dictionary:
	return {&"gain": 0.0, &"depth": 0.3}


# The current pitch offset in cents.
func pitch_cents() -> float:
	return _cents


# The fundamental now, in Hz.
func fundamental_hz() -> float:
	return BASE_HZ * pow(2.0, _cents / 1200.0)


func reach_cents() -> float:
	var depth: float = clampf(get_param(&"depth"), 0.0, 1.0)
	return lerpf(REACH_MIN_CENTS, REACH_MAX_CENTS, depth)


func _step_walk() -> void:
	var reach: float = reach_cents()
	# Ornstein-Uhlenbeck: pulled back to 0, pushed by noise. The noise is
	# scaled so the walk's spread is about a third of the reach.
	var pull: float = 0.35 * CONTROL_STEP
	var push: float = reach * 0.33 * sqrt(2.0 * pull)
	_cents += -pull * _cents + _rng.randfn(0.0, push)
	_cents = clampf(_cents, -reach, reach)


func _synthesize(frames: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(frames)
	var dt: float = 1.0 / mix_rate
	var depth: float = clampf(get_param(&"depth"), 0.0, 1.0)
	var target_freq: float = fundamental_hz()
	for i: int in frames:
		if _control_left <= 0.0:
			_control_left += CONTROL_STEP
			_step_walk()
			target_freq = fundamental_hz()
			_lfo += TAU * 0.27 * CONTROL_STEP
			_swell = 1.0 - 0.5 * depth * (0.5 + 0.5 * sin(_lfo))
		_control_left -= dt
		# Glide to the target so the walk never makes a step in pitch.
		_freq_now += (target_freq - _freq_now) * 0.002
		var sample: float = 0.0
		for p: int in 3:
			_phases[p] += TAU * _freq_now * float(PARTIAL_RATIOS[p]) * dt
			sample += sin(_phases[p]) * float(PARTIAL_LEVELS[p])
		sample *= 0.85 * _swell
		out[i] = Vector2(sample, sample)
	return out
