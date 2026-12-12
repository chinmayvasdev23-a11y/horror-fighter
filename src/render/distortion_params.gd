class_name DistortionParams
extends RefCounted
# The image channels of the distortion stack (technical design 10.1 and 10.3,
# S4.6). Every channel is 0 (off) to 1 (full). The Dread Director (S4.1) fills
# one of these from its tension model; the stack reads it. Keeping it a plain
# value class means the shader, the comfort scaling and the telegraph mask can
# all be tested without the director.

const CHANNELS := [&"chromatic", &"warp", &"vignette", &"desaturation", &"grain", &"scanlines", &"ghosting"]

# Colour fringing at the screen edge.
var chromatic: float = 0.0
# Barrel squeeze and a slow wave across the picture.
var warp: float = 0.0
# Depth of the dark edge vignette (it breathes with the pulse).
var vignette: float = 0.0
# Colour drained towards grey.
var desaturation: float = 0.0
# Film grain.
var grain: float = 0.0
# Scan lines.
var scanlines: float = 0.0
# Double vision. Carried and masked like the others; the feedback buffer that
# draws it comes later (technical design 10.3), so the shader ignores it today.
var ghosting: float = 0.0
# Vignette pulses per second (the heartbeat). The mixer caps it per comfort level.
var pulse_rate: float = 1.0


static func from_dict(values: Dictionary) -> DistortionParams:
	var p: DistortionParams = DistortionParams.new()
	for name_: StringName in CHANNELS:
		if values.has(name_):
			p.set(name_, clampf(float(values[name_]), 0.0, 1.0))
	if values.has(&"pulse_rate"):
		p.pulse_rate = maxf(float(values[&"pulse_rate"]), 0.0)
	return p


func get_channel(name_: StringName) -> float:
	return float(get(name_))


func copy() -> DistortionParams:
	var p: DistortionParams = DistortionParams.new()
	for name_: StringName in CHANNELS:
		p.set(name_, get(name_))
	p.pulse_rate = pulse_rate
	return p


# The larger of each channel of this and `other` (and the faster pulse): two
# sources that both want an image effect, the Dread Director and a
# presentation mode (S5.8), show whichever asks for more of it.
func max_with(other: DistortionParams) -> DistortionParams:
	var p: DistortionParams = DistortionParams.new()
	for name_: StringName in CHANNELS:
		p.set(name_, maxf(get_channel(name_), other.get_channel(name_)))
	p.pulse_rate = maxf(pulse_rate, other.pulse_rate)
	return p


# True when nothing would be drawn, so the stack can skip the screen copy.
func is_idle(epsilon: float = 0.001) -> bool:
	for name_: StringName in CHANNELS:
		if name_ != &"ghosting" and get_channel(name_) > epsilon:
			return false
	return true
