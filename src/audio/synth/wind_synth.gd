class_name WindSynth
extends SynthSource
# Wind: white noise through two cascaded one-pole low-pass filters whose cutoff
# follows slow gusts (a smoothed random walk plus two slow sine waves). The
# left and right channels use separate noise so the wind has width.
#
# Parameters: gain, amount (0 to 1: faster, brighter gusts).

const LOW_CUTOFF_HZ: float = 140.0
const HIGH_CUTOFF_HZ: float = 1400.0
const CONTROL_STEP: float = 0.01

var _gust: float = 0.3
var _gust_target: float = 0.3
var _gust_left: float = 0.0
var _slow: float = 0.0
var _control_left: float = 0.0
var _cut_now: float = LOW_CUTOFF_HZ
var _l1: float = 0.0
var _l2: float = 0.0
var _r1: float = 0.0
var _r2: float = 0.0
var _coeff: float = 0.0


func param_defaults() -> Dictionary:
	return {&"gain": 0.0, &"amount": 0.5}


# The cutoff now, in Hz.
func cutoff_hz() -> float:
	return _cut_now


func _synthesize(frames: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(frames)
	var amount: float = clampf(get_param(&"amount"), 0.0, 1.0)
	for i: int in frames:
		if _control_left <= 0.0:
			_control_left += CONTROL_STEP
			_gust_left -= CONTROL_STEP
			if _gust_left <= 0.0:
				_gust_target = _rng.randf()
				_gust_left = _rng.randf_range(1.5, 4.0) / (0.5 + amount)
			_gust += (_gust_target - _gust) * 0.015 * (0.5 + amount)
			_slow += TAU * (0.07 + 0.2 * amount) * CONTROL_STEP
			var wobble: float = 0.5 + 0.25 * sin(_slow) + 0.25 * sin(_slow * 2.3 + 1.0)
			var shape: float = clampf(0.6 * _gust + 0.4 * wobble, 0.0, 1.0)
			_cut_now = lerpf(LOW_CUTOFF_HZ, HIGH_CUTOFF_HZ, shape * (0.35 + 0.65 * amount))
			_coeff = 1.0 - exp(-TAU * _cut_now / mix_rate)
		_control_left -= 1.0 / mix_rate
		var nl: float = _rng.randf_range(-1.0, 1.0)
		var nr: float = _rng.randf_range(-1.0, 1.0)
		_l1 += _coeff * (nl - _l1)
		_l2 += _coeff * (_l1 - _l2)
		_r1 += _coeff * (nr - _r1)
		_r2 += _coeff * (_r1 - _r2)
		# The filter takes most of the level off the noise; make it up, and
		# swell with the gust.
		var level: float = (2.2 + 2.0 * _gust) * (0.5 + 0.5 * amount)
		out[i] = Vector2(clampf(_l2 * level, -1.0, 1.0), clampf(_r2 * level, -1.0, 1.0))
	return out
