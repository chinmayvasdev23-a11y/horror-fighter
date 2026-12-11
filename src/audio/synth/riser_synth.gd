class_name RiserSynth
extends SynthSource
# A Shepard-Risset riser: partials spaced an octave apart glide upward
# together, each fading in at the bottom of the range and out at the top
# (a raised-cosine envelope over log frequency), so the pitch seems to rise
# for ever while the sound stays inside the same band. A negative speed makes
# it fall.
#
# Method: Shepard 1964 and Risset's continuous version; the construction (octave
# spaced sines, bell-shaped amplitude over log frequency) is the standard one.
#
# Parameters: gain, speed (octaves per second).

const PARTIALS: int = 8
const LOW_HZ: float = 27.5
# Parameters change every CONTROL_BLOCK samples.
const CONTROL_BLOCK: int = 32

# Position of the pattern in octaves, 0 up to 1 (one partial spacing).
var _pos: float = 0.0
var _phases: Array[float] = []


func param_defaults() -> Dictionary:
	return {&"gain": 0.0, &"speed": 0.15}


# Where partial k stands in the band now, 0 (bottom) to 1 (top).
func partial_position(k: int) -> float:
	return fposmod((_pos + float(k)) / float(PARTIALS), 1.0)


func partial_hz(k: int) -> float:
	return LOW_HZ * pow(2.0, partial_position(k) * float(PARTIALS))


# 0 at both ends of the band, 1 in the middle.
func partial_level(k: int) -> float:
	return 0.5 - 0.5 * cos(TAU * partial_position(k))


func _synthesize(frames: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(frames)
	if _phases.size() != PARTIALS:
		_phases.resize(PARTIALS)
		_phases.fill(0.0)
	var dt: float = 1.0 / mix_rate
	var speed: float = get_param(&"speed")
	var hz: Array[float] = []
	var level: Array[float] = []
	hz.resize(PARTIALS)
	level.resize(PARTIALS)
	var i: int = 0
	while i < frames:
		var block: int = mini(CONTROL_BLOCK, frames - i)
		for k: int in PARTIALS:
			hz[k] = partial_hz(k)
			level[k] = partial_level(k)
		for j: int in block:
			var sample: float = 0.0
			for k: int in PARTIALS:
				_phases[k] += TAU * hz[k] * dt
				sample += sin(_phases[k]) * level[k]
			sample *= 0.28
			out[i + j] = Vector2(sample, sample)
		_pos = fposmod(_pos + speed * dt * float(block), float(PARTIALS))
		i += block
	return out
