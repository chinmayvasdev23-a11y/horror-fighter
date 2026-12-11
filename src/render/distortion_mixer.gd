class_name DistortionMixer
extends RefCounted
# Turns the director's raw image channels into what is drawn (S4.6): the
# player's comfort scales, then the fairness mask. Pure logic, real seconds.
#
# Comfort (settings `comfort/*`): `distortion` scales every channel, then
# `warp`, `chromatic`, `ghosting`, `vignette` and `grain` scale their own.
# Photosensitivity mode and flash reduction slow and soften the vignette pulse
# (a pulse that stays under the flash limiter's rate for its level) and halve
# the grain.
#
# Fairness mask (technical design 10.1, D-22): while any telegraph is open,
# warp and ghosting drop to TELEGRAPH_FACTOR (20 %) of their value, for every
# move whether or not it glows (S4.6 card, v2). The drop is quick (it must be
# in place before the swing reads) and the return is slower, so the picture
# does not snap back at the hit.

const TELEGRAPH_FACTOR: float = 0.2
const MASK_FALL_TIME: float = 0.08
const MASK_RISE_TIME: float = 0.4
# Per flash level (FlashLimiter.Level): the most vignette pulses per second,
# the share of the vignette depth that pulses, and the grain scale.
const LEVELS := {
	FlashLimiter.Level.NORMAL: {"max_pulse": 2.0, "pulse_depth": 0.45, "grain": 1.0},
	FlashLimiter.Level.REDUCED: {"max_pulse": 1.5, "pulse_depth": 0.3, "grain": 0.75},
	FlashLimiter.Level.PHOTOSENSITIVE: {"max_pulse": 1.0, "pulse_depth": 0.15, "grain": 0.5},
}
const COMFORT_KEYS := {
	&"chromatic": "comfort/chromatic",
	&"warp": "comfort/warp",
	&"ghosting": "comfort/ghosting",
	&"vignette": "comfort/vignette",
	&"grain": "comfort/grain",
}

# Comfort scale per channel (1 = as the director says) and the master scale.
var master: float = 1.0
var scales: Dictionary = {}
var level: FlashLimiter.Level = FlashLimiter.Level.NORMAL
# Current mask factor for warp and ghosting: 1 when no telegraph is open,
# TELEGRAPH_FACTOR once one has been open for MASK_FALL_TIME.
var mask: float = 1.0

var _telegraph_open: bool = false


func apply_settings(settings: GameSettings) -> void:
	master = settings.get_float("comfort/distortion")
	for name_: StringName in COMFORT_KEYS:
		scales[name_] = settings.get_float(COMFORT_KEYS[name_])
	level = FlashLimiter.level_from_flags(
		settings.get_bool("comfort/flash_reduction"),
		settings.get_bool("comfort/photosensitivity_mode"))


func set_telegraph_open(open: bool) -> void:
	_telegraph_open = open


func is_telegraph_open() -> bool:
	return _telegraph_open


func level_limits() -> Dictionary:
	return LEVELS[level]


# Moves the mask towards its target; call once per frame with real seconds.
func advance(delta: float) -> void:
	if _telegraph_open:
		mask = move_toward(mask, TELEGRAPH_FACTOR, (1.0 - TELEGRAPH_FACTOR) * delta / MASK_FALL_TIME)
	else:
		mask = move_toward(mask, 1.0, (1.0 - TELEGRAPH_FACTOR) * delta / MASK_RISE_TIME)


# The channels to draw for the director's `raw` channels now.
func mix(raw: DistortionParams) -> DistortionParams:
	var out: DistortionParams = raw.copy()
	var limits: Dictionary = level_limits()
	for name_: StringName in DistortionParams.CHANNELS:
		var value: float = raw.get_channel(name_) * master
		if scales.has(name_):
			value *= float(scales[name_])
		if name_ == &"warp" or name_ == &"ghosting":
			value *= mask
		if name_ == &"grain":
			value *= float(limits["grain"])
		out.set(name_, clampf(value, 0.0, 1.0))
	out.pulse_rate = minf(raw.pulse_rate, float(limits["max_pulse"]))
	return out


# Share of the vignette that breathes with the pulse at this comfort level.
func pulse_depth() -> float:
	return float(level_limits()["pulse_depth"])
