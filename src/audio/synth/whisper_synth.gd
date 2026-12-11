class_name WhisperSynth
extends SynthSource
# Whisper bursts: short breathy bursts of band-passed noise, chopped at a
# syllable rate, each placed at its own point between the left and right
# channel (equal-power pan) so they seem to come from around the listener.
# Bursts start at random, on average "density" per second.
#
# The pan is stereo only; it does not follow the camera.
#
# Parameters: gain, density (bursts per second, 0 to 3).

const MAX_BURSTS: int = 4
const CONTROL_STEP: float = 0.02


class Burst extends RefCounted:
	var left_gain: float = 0.7
	var right_gain: float = 0.7
	var duration: float = 0.6
	var age: float = 0.0
	# State-variable band-pass.
	var f: float = 0.2
	var damp: float = 0.35
	var low: float = 0.0
	var band: float = 0.0
	var chop_phase: float = 0.0
	var chop_rate: float = 7.0


var _bursts: Array[Burst] = []
var _started: int = 0
var _control_left: float = 0.0


func param_defaults() -> Dictionary:
	return {&"gain": 0.0, &"density": 0.5}


# How many bursts are sounding now.
func active_bursts() -> int:
	return _bursts.size()


# How many bursts have started since the source was made.
func bursts_started() -> int:
	return _started


# Starts one burst: pan -1 (left) to 1 (right), centre frequency in Hz,
# duration in seconds. Returns false when four are already sounding.
func trigger_burst(pan: float, center_hz: float, duration: float) -> bool:
	if _bursts.size() >= MAX_BURSTS:
		return false
	var burst: Burst = Burst.new()
	var angle: float = (clampf(pan, -1.0, 1.0) + 1.0) * PI * 0.25
	burst.left_gain = cos(angle)
	burst.right_gain = sin(angle)
	burst.duration = maxf(duration, 0.05)
	burst.f = 2.0 * sin(PI * clampf(center_hz, 100.0, mix_rate * 0.3) / mix_rate)
	burst.chop_rate = _rng.randf_range(5.0, 9.0)
	burst.chop_phase = _rng.randf() * TAU
	_bursts.append(burst)
	_started += 1
	return true


func _roll_burst() -> void:
	trigger_burst(_rng.randf_range(-1.0, 1.0), _rng.randf_range(1200.0, 3200.0), _rng.randf_range(0.35, 0.9))


func _synthesize(frames: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(frames)
	var dt: float = 1.0 / mix_rate
	var density: float = clampf(get_param(&"density"), 0.0, 3.0)
	for i: int in frames:
		if _control_left <= 0.0:
			_control_left += CONTROL_STEP
			if density > 0.0 and _rng.randf() < density * CONTROL_STEP:
				_roll_burst()
		_control_left -= dt
		var left: float = 0.0
		var right: float = 0.0
		var k: int = _bursts.size() - 1
		while k >= 0:
			var b: Burst = _bursts[k]
			if b.age >= b.duration:
				_bursts.remove_at(k)
				k -= 1
				continue
			var window: float = sin(PI * b.age / b.duration)
			window *= window
			var chop: float = 0.55 + 0.45 * sin(b.chop_phase)
			b.chop_phase += TAU * b.chop_rate * dt
			var noise: float = _rng.randf_range(-1.0, 1.0)
			b.low += b.f * b.band
			var high: float = noise - b.low - b.damp * b.band
			b.band += b.f * high
			var s: float = clampf(b.band * 0.9, -1.0, 1.0) * window * chop
			left += s * b.left_gain
			right += s * b.right_gain
			b.age += dt
			k -= 1
		out[i] = Vector2(clampf(left, -1.0, 1.0), clampf(right, -1.0, 1.0))
	return out
