class_name PresentationMode
extends Resource
# One presentation mode preset (technical design 11.6, S5.8): flashback, dream,
# hallucination or delusion. A story sequence switches it on and off with a
# `PresentationStep`; while it is on it bundles
# - image values for the distortion stack (`image`),
# - a low-pass cutoff per audio bus (`bus_muffle`),
# - how comic panels are drawn (`panel_*`, read by the comic presenter, S5.6),
# - how the UI is drawn (`ui_*`).
# Every value is the mode at full strength; the controller scales it by how far
# the mode has faded in. Nothing here is gameplay: the values only go to the
# presentation layers, and the distortion stack still applies the comfort
# settings and its telegraph mask (warp and ghosting drop to 20 % while a
# telegraph is open, D-22) to whatever a mode asks for.

# The highest vignette pulse rate a mode may ask for (the Normal comfort
# level's cap, `DistortionMixer.LEVELS`).
const MAX_PULSE_RATE: float = 2.0
# Lowest low-pass cutoff a mode may ask for: below this speech is unreadable.
const MIN_MUFFLE_HZ: float = 300.0
# A tint over the HUD stays light so the bars and prompts read through it.
const MAX_UI_TINT: float = 0.5
const MAX_UI_GLITCH: float = 0.5
# Copies of `DistortionParams.CHANNELS`, `AudioBusSetup.MUFFLE_BUSES` and
# `AudioBusSetup.LOWPASS_OPEN_HZ`: this is foundation data and must not call the
# render or audio layers above it (like `DreadProfile.CHANNELS`).
# `test_presentation_modes` checks that the copies match.
const IMAGE_CHANNELS := [&"chromatic", &"warp", &"vignette", &"desaturation", &"grain", &"scanlines", &"ghosting"]
const MUFFLE_BUSES := ["Music", "SFX", "Voice", "Dread", "Ambience"]
const LOWPASS_OPEN_HZ: float = 20500.0

@export var mode_id: StringName = &""
# Translation key of the mode's name (codex and captions).
@export var name_key: String = ""
# Seconds to fade in or out when the step does not say.
@export var default_fade: float = 0.8

# Image channel (`IMAGE_CHANNELS`) -> 0..1, and `pulse_rate`.
# Channels left out are 0.
@export var image: Dictionary = {}
# Audio bus (`MUFFLE_BUSES`) -> low-pass cutoff in Hz.
@export var bus_muffle: Dictionary = {}

# Comic panels. The tint's alpha is its strength (0 = none). Saturation is a
# multiplier (1 = unchanged). Line boil is the extra wobble of panel lines, 0..1.
@export var panel_tint: Color = Color(1.0, 1.0, 1.0, 0.0)
@export_range(0.0, 2.0, 0.01) var panel_saturation: float = 1.0
@export_range(0.0, 1.0, 0.01) var panel_line_boil: float = 0.0

# UI. The tint's alpha is its strength. Glitch is the share of UI text and
# icons that shake or tear (the same channel as the dread `ui_glitch`).
@export var ui_tint: Color = Color(1.0, 1.0, 1.0, 0.0)
@export_range(0.0, 1.0, 0.01) var ui_glitch: float = 0.0


# The mode's image value for one channel at full strength.
func image_value(channel: StringName) -> float:
	if image.has(channel):
		var v: float = float(image[channel])
		return v
	return 0.0


# True when the mode changes nothing.
func is_empty() -> bool:
	for key: Variant in image.keys():
		var v: float = float(image[key])
		if v > 0.0:
			return false
	return (
		bus_muffle.is_empty()
		and panel_tint.a <= 0.0
		and is_equal_approx(panel_saturation, 1.0)
		and panel_line_boil <= 0.0
		and ui_tint.a <= 0.0
		and ui_glitch <= 0.0
	)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, mode_id != &"", "mode_id is empty")
	DataValidation.check(errors, not name_key.is_empty(), "name_key is empty")
	DataValidation.check(errors, default_fade >= 0.0, "default_fade must not be negative")
	for key: Variant in image.keys():
		var channel: StringName = StringName(str(key))
		if channel != &"pulse_rate" and not IMAGE_CHANNELS.has(channel):
			errors.append("image names unknown channel '%s'" % key)
			continue
		if not (image[key] is float or image[key] is int):
			errors.append("image['%s'] is not a number" % key)
			continue
		var v: float = float(image[key])
		if channel == &"pulse_rate":
			DataValidation.check(errors, v >= 0.0 and v <= MAX_PULSE_RATE, "pulse_rate must be 0 to %s" % MAX_PULSE_RATE)
		else:
			DataValidation.check(errors, v >= 0.0 and v <= 1.0, "image['%s'] must be 0 to 1" % key)
	for key: Variant in bus_muffle.keys():
		if not MUFFLE_BUSES.has(str(key)):
			errors.append("bus_muffle names bus '%s', which has no Muffle filter" % key)
			continue
		if not (bus_muffle[key] is float or bus_muffle[key] is int):
			errors.append("bus_muffle['%s'] is not a number" % key)
			continue
		var hz: float = float(bus_muffle[key])
		DataValidation.check(
			errors, hz >= MIN_MUFFLE_HZ and hz < LOWPASS_OPEN_HZ,
			"bus_muffle['%s'] must be %s Hz or more and below the open value" % [key, MIN_MUFFLE_HZ])
	DataValidation.check(errors, panel_saturation >= 0.0 and panel_saturation <= 2.0, "panel_saturation must be 0 to 2")
	DataValidation.check(errors, panel_line_boil >= 0.0 and panel_line_boil <= 1.0, "panel_line_boil must be 0 to 1")
	DataValidation.check(errors, ui_tint.a <= MAX_UI_TINT, "ui_tint strength must be at most %s" % MAX_UI_TINT)
	DataValidation.check(errors, ui_glitch >= 0.0 and ui_glitch <= MAX_UI_GLITCH, "ui_glitch must be 0 to %s" % MAX_UI_GLITCH)
	DataValidation.check(errors, not is_empty(), "the mode changes nothing")
	return errors
