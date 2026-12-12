class_name PresentationLook
extends RefCounted
# What every presentation mode that is on, blended, asks the screen, the mix
# and the UI to look like right now (S5.8). `PresentationModeController.look()`
# builds one; the director sends `image` to the distortion stack and
# `bus_muffle` to the audio director, and the comic presenter (S5.6) and the
# UI read the rest. A neutral look changes nothing.

# Image channels to add to the distortion stack (before comfort and the mask).
var image: DistortionParams = DistortionParams.new()
# Bus name -> low-pass cutoff in Hz; only buses a mode muffles are listed.
var bus_muffle: Dictionary = {}
# Tints: rgb is the colour, alpha the strength (0 = none).
var panel_tint: Color = Color(1.0, 1.0, 1.0, 0.0)
var ui_tint: Color = Color(1.0, 1.0, 1.0, 0.0)
# Multiplier on the colour of comic panels (1 = unchanged).
var panel_saturation: float = 1.0
# Extra wobble of panel lines, 0..1.
var panel_line_boil: float = 0.0
# Share of UI text and icons that shake or tear, 0..1.
var ui_glitch: float = 0.0


func _init() -> void:
	image.pulse_rate = 0.0


func is_neutral(epsilon: float = 0.001) -> bool:
	if not image.is_idle(epsilon) or image.ghosting > epsilon:
		return false
	return (
		bus_muffle.is_empty()
		and panel_tint.a <= epsilon
		and ui_tint.a <= epsilon
		and absf(panel_saturation - 1.0) <= epsilon
		and panel_line_boil <= epsilon
		and ui_glitch <= epsilon
	)
