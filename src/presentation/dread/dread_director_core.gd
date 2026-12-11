class_name DreadDirectorCore
extends RefCounted
# The Dread Director's logic (technical design 10.1, S4.1). Pure logic, no
# scene tree, real seconds. `DreadDirector` (the node) feeds it events and
# sends its channels on.
#
# Tension T (0..1): impulses add to it; it relaxes toward the profile's
# baseline for the boss phase and HP; after a peak above the profile's
# threshold, positive impulses are blocked for the refractory time.
#
# Channels (`DreadProfile.CHANNELS`) = profile curve(T) x comfort x fairness
# mask, with two exceptions:
# - Image channels are left raw here (no comfort, no mask): `DistortionMixer`
#   applies the comfort scales and the 20 % warp and ghosting mask, and doing
#   it twice would square them.
# - Audio channels have no comfort scale; the `audio/dread` bus volume is the
#   player's control.
#
# Fairness mask while any telegraph is open (from `open_telegraph` until
# `close_telegraph`, normally the first active frame): whispers stop (no fake
# telegraph audio), the UI glitch drops to TELEGRAPH_FACTOR, and the uncanny
# layers drop toward TELEGRAPH_FACTOR by the cue's `strength` (D-33: a weaker
# telegraph keeps more of the uncanny motion). The mask moves quickly in and
# slowly out, like the distortion mixer's.

const TELEGRAPH_FACTOR: float = 0.2
const MASK_FALL_TIME: float = 0.08
const MASK_RISE_TIME: float = 0.4
const IMAGE_CHANNELS := [&"chromatic", &"warp", &"vignette", &"desaturation", &"grain", &"scanlines", &"ghosting"]
# Non-image channel -> its comfort setting.
const COMFORT_KEYS := {
	&"fov_breathing": "comfort/fov_effects",
	&"roll_drift": "comfort/camera_shake",
	&"uncanny": "comfort/uncanny_motion",
	&"ui_glitch": "comfort/distortion",
}

var profile: DreadProfile = DreadProfile.new()
var tension: float = 0.0
var phase_index: int = 0
var boss_hp_ratio: float = 1.0
var player_hp_ratio: float = 1.0
# Seconds left in the refractory period (0 = impulses allowed).
var refractory_left: float = 0.0
var time_since_damage: float = 0.0
# False during cutscenes or menus: every channel reads 0 and tension holds.
var active: bool = true
# Comfort scale per non-image channel (1 = as the profile says).
var comfort: Dictionary = {}
# Current mask factors (1 = no telegraph).
var whisper_mask: float = 1.0
var glitch_mask: float = 1.0
var uncanny_mask: float = 1.0

# Open telegraphs: key -> strength (D-33).
var _telegraphs: Dictionary = {}
var _low_hp_fired: bool = false


func _init(p: DreadProfile = null) -> void:
	if p != null:
		profile = p
	tension = target_baseline()


func set_profile(p: DreadProfile) -> void:
	profile = p if p != null else DreadProfile.new()


func apply_settings(settings: GameSettings) -> void:
	for name_: StringName in COMFORT_KEYS:
		comfort[name_] = settings.get_float(COMFORT_KEYS[name_])


func target_baseline() -> float:
	return profile.baseline(phase_index, boss_hp_ratio)


# Adds to T. Positive impulses are blocked while refractory; reaching the
# peak threshold starts the refractory period. Returns the change applied.
func impulse(amount: float) -> float:
	if not active:
		return 0.0
	if amount > 0.0 and refractory_left > 0.0:
		return 0.0
	var before: float = tension
	tension = clampf(tension + amount, 0.0, 1.0)
	if amount > 0.0 and tension >= profile.peak_threshold:
		refractory_left = profile.refractory_time
	return tension - before


func is_refractory() -> bool:
	return refractory_left > 0.0


# --- Events -----------------------------------------------------------------

func start_encounter(p: DreadProfile) -> void:
	set_profile(p)
	phase_index = 0
	boss_hp_ratio = 1.0
	player_hp_ratio = 1.0
	refractory_left = 0.0
	time_since_damage = 0.0
	_low_hp_fired = false
	_telegraphs.clear()
	tension = target_baseline()


func on_phase_changed(index: int) -> void:
	if index == phase_index:
		return
	phase_index = maxi(index, 0)
	impulse(profile.phase_change_impulse)


func on_special_windup() -> void:
	impulse(profile.special_windup_impulse)


func on_player_hit() -> void:
	time_since_damage = 0.0
	impulse(profile.player_hit_impulse)


func on_near_miss() -> void:
	impulse(profile.near_miss_impulse)


func on_heal() -> void:
	impulse(profile.heal_impulse)


func set_boss_hp(ratio: float) -> void:
	boss_hp_ratio = clampf(ratio, 0.0, 1.0)


# Fires the low-HP impulse once each time the ratio drops below the profile's
# line; rising back above it re-arms it.
func set_player_hp(ratio: float) -> void:
	player_hp_ratio = clampf(ratio, 0.0, 1.0)
	if player_hp_ratio < profile.player_low_hp_ratio:
		if not _low_hp_fired:
			_low_hp_fired = true
			impulse(profile.player_low_hp_impulse)
	else:
		_low_hp_fired = false


func open_telegraph(key: StringName, strength: float = 1.0) -> void:
	_telegraphs[key] = clampf(strength, 0.0, 1.0)


func close_telegraph(key: StringName) -> void:
	_telegraphs.erase(key)


func is_telegraph_open() -> bool:
	return not _telegraphs.is_empty()


# The strongest open telegraph's strength (0 when none is open).
func telegraph_strength() -> float:
	var s: float = 0.0
	for key: Variant in _telegraphs:
		var v: float = float(_telegraphs[key])
		s = maxf(s, v)
	return s


# --- Time -------------------------------------------------------------------

func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	_advance_masks(delta)
	if not active:
		return
	time_since_damage += delta
	refractory_left = maxf(refractory_left - delta, 0.0)
	var rate: float = profile.relax_rate
	if time_since_damage >= profile.calm_after:
		rate *= profile.calm_relax_multiplier
	tension = move_toward(tension, target_baseline(), rate * delta)


func _advance_masks(delta: float) -> void:
	var fall: float = (1.0 - TELEGRAPH_FACTOR) * delta / MASK_FALL_TIME
	var rise: float = (1.0 - TELEGRAPH_FACTOR) * delta / MASK_RISE_TIME
	var open: bool = is_telegraph_open()
	whisper_mask = move_toward(whisper_mask, 0.0 if open else 1.0, (fall if open else rise) / (1.0 - TELEGRAPH_FACTOR))
	glitch_mask = move_toward(glitch_mask, TELEGRAPH_FACTOR if open else 1.0, fall if open else rise)
	var uncanny_target: float = 1.0
	if open:
		uncanny_target = lerpf(1.0, TELEGRAPH_FACTOR, telegraph_strength())
	uncanny_mask = move_toward(uncanny_mask, uncanny_target, fall if uncanny_target < uncanny_mask else rise)


# --- Output -----------------------------------------------------------------

# One channel's value now: 0..1 for every channel except `heartbeat_rate`
# (bpm) and `pulse_rate` (pulses per second).
func channel(name_: StringName) -> float:
	if not active:
		return 0.0
	var v: float = profile.shape(name_, tension)
	match name_:
		&"heartbeat_rate":
			var low_hp: float = clampf(1.0 - player_hp_ratio / maxf(profile.player_low_hp_ratio, 0.01), 0.0, 1.0)
			return lerpf(profile.heartbeat_bpm_min, profile.heartbeat_bpm_max, v) + profile.low_hp_bpm_bonus * low_hp
		&"pulse_rate":
			return lerpf(profile.pulse_rate_min, profile.pulse_rate_max, v)
		&"whisper_gain", &"whisper_density":
			v *= whisper_mask
		&"ui_glitch":
			v *= glitch_mask
		&"uncanny":
			v *= uncanny_mask
	if COMFORT_KEYS.has(name_) and comfort.has(name_):
		v *= float(comfort[name_])
	return clampf(v, 0.0, 1.0)


func channels() -> Dictionary:
	var out: Dictionary = {}
	for name_: StringName in DreadProfile.CHANNELS:
		out[name_] = channel(name_)
	out[&"tension"] = tension
	return out


# The image channels for the distortion stack (raw; its mixer applies comfort
# and the telegraph mask).
func distortion_params() -> DistortionParams:
	var values: Dictionary = {}
	for name_: StringName in IMAGE_CHANNELS:
		values[name_] = channel(name_)
	values[&"pulse_rate"] = channel(&"pulse_rate")
	return DistortionParams.from_dict(values)
