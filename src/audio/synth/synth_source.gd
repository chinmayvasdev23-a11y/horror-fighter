class_name SynthSource
extends RefCounted
# Base of the procedural sound sources (technical design §10.2). A source is
# pure logic: render(frames) returns that many stereo frames and keeps its own
# state, so tests need no scene tree and no audio device. SynthVoicePlayer
# feeds the frames to an AudioStreamGenerator.
#
# Every source has a "gain" parameter (0 = silent, 1 = its full level); other
# parameters are named by the subclass in param_defaults(). The gain is ramped
# across each block so a change never clicks, and a source whose gain is 0
# renders silence without running its synthesis.
#
# Randomness here is presentation randomness: each source has its own seeded
# generator and never touches the run's DeterministicRng.

const DEFAULT_MIX_RATE: float = 22050.0
# Below this amplitude a source counts as silent.
const SILENT_GAIN: float = 0.0005

var mix_rate: float = DEFAULT_MIX_RATE

var _params: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _gain_now: float = 0.0
var _zeros: PackedVector2Array = PackedVector2Array()


func _init(rate: float = DEFAULT_MIX_RATE, seed_value: int = 1) -> void:
	mix_rate = rate
	_rng.seed = seed_value
	_params = param_defaults().duplicate()


# Parameter names with their default values; "gain" is always among them.
func param_defaults() -> Dictionary:
	return {&"gain": 0.0}


func set_param(param: StringName, value: float) -> void:
	if _params.has(param):
		_params[param] = value


func get_param(param: StringName) -> float:
	return float(_params.get(param, 0.0))


# True when the source makes no sound now and will make none until its gain
# is raised.
func is_silent() -> bool:
	return _gain_now < SILENT_GAIN and get_param(&"gain") < SILENT_GAIN


# The frames of the next `frames` samples, left in x and right in y, within
# -1..1.
func render(frames: int) -> PackedVector2Array:
	var target: float = clampf(get_param(&"gain"), 0.0, 1.0)
	if _gain_now < SILENT_GAIN and target < SILENT_GAIN:
		_gain_now = 0.0
		return _silence(frames)
	var out: PackedVector2Array = _synthesize(frames)
	var count: int = out.size()
	if count > 0:
		var step: float = (target - _gain_now) / float(count)
		var level: float = _gain_now
		for i: int in count:
			level += step
			out[i] *= level
	_gain_now = target
	return out


# The sound at full level; subclasses fill exactly `frames` frames.
func _synthesize(frames: int) -> PackedVector2Array:
	return _silence(frames)


func _silence(frames: int) -> PackedVector2Array:
	if _zeros.size() != frames:
		_zeros = PackedVector2Array()
		_zeros.resize(frames)
	return _zeros.duplicate()
