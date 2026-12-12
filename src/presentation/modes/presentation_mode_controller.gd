class_name PresentationModeController
extends RefCounted
# Which presentation modes are on and how far each has faded in (S5.8,
# technical design 11.6). Pure logic in real seconds: the director calls
# `advance(dt)` every frame and applies `look()`.
#
# A mode has a weight from 0 (off) to 1 (full) that moves linearly towards its
# target over the fade time (0 seconds = at once). Several modes may be on;
# `look()` blends them with rules that do not depend on the order they were
# switched on:
# - image channels: the largest value * weight (two modes never add up past
#   what the stronger one asks for; comfort scales and the telegraph mask are
#   applied later, by the distortion stack);
# - bus low-pass: each mode's cutoff moves from the open value to its own in
#   log steps (so half weight is half way in octaves); the lowest cutoff wins;
# - tints: the mean colour of the modes that tint, weighted by strength; the
#   strength is the largest weight * alpha;
# - panel saturation: the product of each mode's saturation moved from 1 by
#   its weight;
# - panel line boil and UI glitch: the largest value * weight.

# A weight below this counts as off.
const EPSILON: float = 0.001

var _modes: Dictionary = {}
# Mode id -> weight (only modes that are on or fading out).
var _weights: Dictionary = {}
var _targets: Dictionary = {}
# Mode id -> weight change per second.
var _rates: Dictionary = {}


# Adds a mode, or replaces the one with the same id. Returns false and adds
# nothing when it does not validate.
func add_mode(mode: PresentationMode) -> bool:
	if mode == null:
		return false
	var errors: PackedStringArray = mode.validate()
	if not errors.is_empty():
		GameLog.warn(&"presentation", "mode not added: " + "; ".join(errors))
		return false
	_modes[mode.mode_id] = mode
	return true


func add_modes(modes: Array) -> int:
	var added: int = 0
	for item: Variant in modes:
		if add_mode(item as PresentationMode):
			added += 1
	return added


func has_mode(mode_id: StringName) -> bool:
	return _modes.has(mode_id)


func mode_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for key: Variant in _modes.keys():
		out.append(key as StringName)
	return out


# Turns a mode on or off over `fade` seconds (negative: the mode's own
# `default_fade`). Returns false for a mode that was never added. Turning off
# a mode that is not on does nothing.
func set_mode(mode_id: StringName, enabled: bool, fade: float = -1.0) -> bool:
	var mode: PresentationMode = _modes.get(mode_id) as PresentationMode
	if mode == null:
		GameLog.warn(&"presentation", "unknown presentation mode '%s'" % mode_id)
		return false
	if not enabled and not _weights.has(mode_id):
		return true
	var seconds: float = mode.default_fade if fade < 0.0 else fade
	var target: float = 1.0 if enabled else 0.0
	if not _weights.has(mode_id):
		_weights[mode_id] = 0.0
	_targets[mode_id] = target
	if seconds <= 0.0:
		_weights[mode_id] = target
		_rates[mode_id] = 1.0
	else:
		_rates[mode_id] = 1.0 / seconds
	_drop_if_off(mode_id)
	return true


# True when the mode has been asked to be on (it may still be fading in).
func is_on(mode_id: StringName) -> bool:
	return _targets.has(mode_id) and float(_targets[mode_id]) > 0.0


# 0 when off, 1 when fully on.
func weight_of(mode_id: StringName) -> float:
	return float(_weights.get(mode_id, 0.0))


# Modes that are on or fading, in the order they were switched on.
func active_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for key: Variant in _weights.keys():
		out.append(key as StringName)
	return out


func is_idle() -> bool:
	return _weights.is_empty()


# Turns every mode off over `fade` seconds (0: at once).
func clear(fade: float = 0.0) -> void:
	for id: StringName in active_ids():
		set_mode(id, false, fade)


# Moves every fade on by `dt` real seconds.
func advance(dt: float) -> void:
	for id: StringName in active_ids():
		var weight: float = float(_weights[id])
		_weights[id] = move_toward(weight, float(_targets[id]), float(_rates[id]) * dt)
		_drop_if_off(id)


# The blended result for the modes as they are now.
func look() -> PresentationLook:
	var out: PresentationLook = PresentationLook.new()
	var panel_sum: Color = Color(0.0, 0.0, 0.0, 0.0)
	var panel_weight: float = 0.0
	var ui_sum: Color = Color(0.0, 0.0, 0.0, 0.0)
	var ui_weight: float = 0.0
	for id: StringName in active_ids():
		var w: float = float(_weights[id])
		if w <= EPSILON:
			continue
		var mode: PresentationMode = _modes[id] as PresentationMode
		for channel: StringName in DistortionParams.CHANNELS:
			out.image.set(channel, maxf(out.image.get_channel(channel), mode.image_value(channel) * w))
		out.image.pulse_rate = maxf(out.image.pulse_rate, mode.image_value(&"pulse_rate") * w)
		for key: Variant in mode.bus_muffle.keys():
			var bus: StringName = StringName(str(key))
			var target_hz: float = float(mode.bus_muffle[key])
			var cutoff: float = AudioBusSetup.LOWPASS_OPEN_HZ * pow(target_hz / AudioBusSetup.LOWPASS_OPEN_HZ, w)
			out.bus_muffle[bus] = minf(float(out.bus_muffle.get(bus, AudioBusSetup.LOWPASS_OPEN_HZ)), cutoff)
		var panel_strength: float = w * mode.panel_tint.a
		if panel_strength > 0.0:
			panel_sum += Color(mode.panel_tint.r, mode.panel_tint.g, mode.panel_tint.b, 0.0) * panel_strength
			panel_weight += panel_strength
			out.panel_tint.a = maxf(out.panel_tint.a, panel_strength)
		var ui_strength: float = w * mode.ui_tint.a
		if ui_strength > 0.0:
			ui_sum += Color(mode.ui_tint.r, mode.ui_tint.g, mode.ui_tint.b, 0.0) * ui_strength
			ui_weight += ui_strength
			out.ui_tint.a = maxf(out.ui_tint.a, ui_strength)
		out.panel_saturation *= lerpf(1.0, mode.panel_saturation, w)
		out.panel_line_boil = maxf(out.panel_line_boil, mode.panel_line_boil * w)
		out.ui_glitch = maxf(out.ui_glitch, mode.ui_glitch * w)
	if panel_weight > 0.0:
		out.panel_tint = Color(panel_sum.r / panel_weight, panel_sum.g / panel_weight, panel_sum.b / panel_weight, out.panel_tint.a)
	if ui_weight > 0.0:
		out.ui_tint = Color(ui_sum.r / ui_weight, ui_sum.g / ui_weight, ui_sum.b / ui_weight, out.ui_tint.a)
	return out


# A mode that has faded out of the books stops being tracked.
func _drop_if_off(mode_id: StringName) -> void:
	if float(_weights.get(mode_id, 0.0)) <= 0.0 and float(_targets.get(mode_id, 0.0)) <= 0.0:
		_weights.erase(mode_id)
		_targets.erase(mode_id)
		_rates.erase(mode_id)
