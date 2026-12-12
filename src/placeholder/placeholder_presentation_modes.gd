class_name PlaceholderPresentationModes
extends RefCounted
# The four presentation mode presets (S5.8), built in code and saved as .tres
# under res://content/presentation by tools/headless/export_placeholders.gd so
# they can be tuned in the inspector. Values are a first guess for the look to
# be judged by eye (capture scenario `presentation_modes`); none flashes, and
# the strongest warp and ghosting sit well under 1 because the telegraph mask
# (D-22) drops them further during a fight.
#
#   flashback     faded and warm, a little grain, sounds as if heard through a wall
#   dream         soft, doubled and slow, everything a bit far away
#   hallucination colour fringes, a swimming picture, voices thin and wrong
#   delusion      closing vignette, cold scan lines, a red cast over everything

const DIR: String = "res://content/presentation"

const FLASHBACK: StringName = &"flashback"
const DREAM: StringName = &"dream"
const HALLUCINATION: StringName = &"hallucination"
const DELUSION: StringName = &"delusion"


static func ids() -> Array[StringName]:
	return [FLASHBACK, DREAM, HALLUCINATION, DELUSION]


static func path_of(mode_id: StringName) -> String:
	return DIR.path_join("%s.tres" % mode_id)


static func all_modes() -> Array[PresentationMode]:
	return [flashback(), dream(), hallucination(), delusion()]


static func flashback() -> PresentationMode:
	var m: PresentationMode = PresentationMode.new()
	m.mode_id = FLASHBACK
	m.name_key = "PRESENTATION_FLASHBACK"
	m.default_fade = 0.8
	m.image = {&"desaturation": 0.75, &"vignette": 0.5, &"grain": 0.35, &"chromatic": 0.1, &"pulse_rate": 0.5}
	m.bus_muffle = {&"Ambience": 2500.0, &"SFX": 6000.0, &"Music": 8000.0}
	m.panel_tint = Color(0.88, 0.72, 0.5, 0.5)
	m.panel_saturation = 0.5
	m.panel_line_boil = 0.1
	m.ui_tint = Color(0.88, 0.72, 0.5, 0.25)
	return m


static func dream() -> PresentationMode:
	var m: PresentationMode = PresentationMode.new()
	m.mode_id = DREAM
	m.name_key = "PRESENTATION_DREAM"
	m.default_fade = 1.5
	m.image = {&"warp": 0.35, &"ghosting": 0.6, &"vignette": 0.3, &"desaturation": 0.15, &"chromatic": 0.2, &"pulse_rate": 0.4}
	m.bus_muffle = {&"SFX": 2500.0, &"Music": 5000.0, &"Voice": 4000.0}
	m.panel_tint = Color(0.62, 0.62, 0.95, 0.4)
	m.panel_saturation = 0.8
	m.panel_line_boil = 0.5
	m.ui_tint = Color(0.62, 0.62, 0.95, 0.2)
	m.ui_glitch = 0.1
	return m


static func hallucination() -> PresentationMode:
	var m: PresentationMode = PresentationMode.new()
	m.mode_id = HALLUCINATION
	m.name_key = "PRESENTATION_HALLUCINATION"
	m.default_fade = 0.6
	m.image = {&"chromatic": 0.6, &"warp": 0.5, &"ghosting": 0.5, &"grain": 0.3, &"vignette": 0.4, &"pulse_rate": 1.2}
	m.bus_muffle = {&"Voice": 1800.0, &"Ambience": 3000.0}
	m.panel_tint = Color(0.5, 0.9, 0.6, 0.35)
	m.panel_saturation = 1.4
	m.panel_line_boil = 0.8
	m.ui_glitch = 0.35
	return m


static func delusion() -> PresentationMode:
	var m: PresentationMode = PresentationMode.new()
	m.mode_id = DELUSION
	m.name_key = "PRESENTATION_DELUSION"
	m.default_fade = 1.0
	m.image = {&"vignette": 0.7, &"desaturation": 0.35, &"scanlines": 0.2, &"chromatic": 0.15, &"warp": 0.1, &"pulse_rate": 0.8}
	m.bus_muffle = {&"Voice": 1200.0, &"Music": 1500.0}
	m.panel_tint = Color(0.8, 0.3, 0.3, 0.4)
	m.panel_saturation = 0.9
	m.panel_line_boil = 0.35
	m.ui_tint = Color(0.8, 0.3, 0.3, 0.3)
	m.ui_glitch = 0.2
	return m
