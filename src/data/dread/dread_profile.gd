class_name DreadProfile
extends Resource
# How one boss shapes the Dread Director's tension (technical design 10.1,
# S4.1). `BossDefinition.dread_profile_id` names a profile; a boss without one
# uses `DreadProfile.new()` (the defaults below).
#
# Tension T is 0 to 1. Impulses add to it, it relaxes toward a baseline at
# `relax_rate` per second, and after a peak above `peak_threshold` new impulses
# are blocked for `refractory_time` seconds so it breathes instead of staying
# maxed. Each output channel is `channel_gain * curve(T)`: the channel's curve
# in `channel_curves` if there is one, otherwise T itself. Times are real
# seconds (presentation), not the combat clock.

const CHANNELS := [
	# Audio.
	&"drone_gain", &"drone_depth", &"heartbeat_gain", &"heartbeat_rate", &"whisper_gain", &"whisper_density",
	&"wind_gain", &"music_intensity",
	# Image (raw: the distortion mixer applies comfort and the telegraph mask).
	&"chromatic", &"warp", &"vignette", &"desaturation", &"grain", &"scanlines", &"ghosting", &"pulse_rate",
	# Camera, animation, UI.
	&"fov_breathing", &"roll_drift", &"uncanny", &"ui_glitch",
]

@export var profile_id: StringName = &""

# Baseline per boss phase (index 0 = first phase); the last value serves later
# phases. The baseline also rises by `low_hp_baseline` as the boss's HP falls.
@export var phase_baselines: PackedFloat32Array = PackedFloat32Array([0.15, 0.3, 0.45])
@export_range(0.0, 1.0, 0.01) var low_hp_baseline: float = 0.15
# Relaxation toward the baseline, in T per second.
@export_range(0.0, 2.0, 0.01) var relax_rate: float = 0.06
# After this long without the player taking damage, relaxation runs
# `calm_relax_multiplier` times faster.
@export var calm_after: float = 8.0
@export var calm_relax_multiplier: float = 1.5
@export_range(0.0, 1.0, 0.01) var peak_threshold: float = 0.85
@export var refractory_time: float = 6.0

# Impulses (technical design 10.1).
@export var phase_change_impulse: float = 0.30
@export var special_windup_impulse: float = 0.25
@export var player_low_hp_impulse: float = 0.15
@export var player_hit_impulse: float = 0.08
@export var near_miss_impulse: float = 0.10
# A heal lowers tension (a negative impulse is never blocked by the refractory period).
@export var heal_impulse: float = -0.05
# Player HP ratio below which `player_low_hp_impulse` fires (once per dip).
@export_range(0.0, 1.0, 0.01) var player_low_hp_ratio: float = 0.3

# Channel scale (channel name -> float, default 1) and shape (channel name ->
# Curve over T in 0..1, default linear).
@export var channel_gains: Dictionary = {}
@export var channel_curves: Dictionary = {}

# Heartbeat rate in bpm at T = 0 and at T = 1 (the channel `heartbeat_rate` is
# 0..1 between them); low player HP adds up to `low_hp_bpm_bonus`.
@export var heartbeat_bpm_min: float = 62.0
@export var heartbeat_bpm_max: float = 138.0
@export var low_hp_bpm_bonus: float = 20.0
# Vignette pulses per second at T = 0 and T = 1 (before comfort caps).
@export var pulse_rate_min: float = 0.6
@export var pulse_rate_max: float = 2.0


func baseline(phase_index: int, boss_hp_ratio: float) -> float:
	var base: float = 0.0
	if not phase_baselines.is_empty():
		base = phase_baselines[clampi(phase_index, 0, phase_baselines.size() - 1)]
	return clampf(base + low_hp_baseline * (1.0 - clampf(boss_hp_ratio, 0.0, 1.0)), 0.0, 1.0)


func gain_of(channel: StringName) -> float:
	if channel_gains.has(channel):
		var g: float = float(channel_gains[channel])
		return g
	return 1.0


# The profile's value for one channel at tension t, 0..1 before the gain clamp.
func shape(channel: StringName, t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	if channel_curves.has(channel):
		var curve: Curve = channel_curves[channel] as Curve
		if curve != null:
			x = curve.sample_baked(x)
	return clampf(x * gain_of(channel), 0.0, 1.0)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if phase_baselines.is_empty():
		errors.append("phase_baselines is empty")
	for b: float in phase_baselines:
		if b < 0.0 or b > 1.0:
			errors.append("phase baseline %s is outside 0..1" % b)
	if relax_rate <= 0.0:
		errors.append("relax_rate must be above 0")
	if refractory_time < 0.0:
		errors.append("refractory_time must not be negative")
	if peak_threshold <= 0.0 or peak_threshold > 1.0:
		errors.append("peak_threshold must be in (0, 1]")
	if heartbeat_bpm_max < heartbeat_bpm_min:
		errors.append("heartbeat_bpm_max is below heartbeat_bpm_min")
	if pulse_rate_max < pulse_rate_min:
		errors.append("pulse_rate_max is below pulse_rate_min")
	for key: Variant in channel_gains.keys():
		if not CHANNELS.has(StringName(str(key))):
			errors.append("channel_gains names unknown channel '%s'" % key)
	for key: Variant in channel_curves.keys():
		if not CHANNELS.has(StringName(str(key))):
			errors.append("channel_curves names unknown channel '%s'" % key)
		elif not (channel_curves[key] is Curve):
			errors.append("channel_curves['%s'] is not a Curve" % key)
	return errors
