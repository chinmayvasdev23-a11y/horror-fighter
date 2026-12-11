class_name SettingsMenuModel
extends RefCounted
# What the settings menu shows (build plan S4.10), as data: tabs, and per tab
# the rows with their kind, range and text keys. Built from GameSettings.SPEC
# so a new setting cannot be forgotten: a test checks that every key in SPEC
# (but the remaps, which the controls tab edits on its own) has a row.
# Pure logic; SettingsMenu draws it.

enum Kind { SLIDER, TOGGLE, OPTION }

const TAB_AUDIO: StringName = &"audio"
const TAB_DISPLAY: StringName = &"display"
const TAB_COMFORT: StringName = &"comfort"
const TAB_GAMEPLAY: StringName = &"gameplay"
const TAB_CAPTIONS: StringName = &"captions"
const TAB_CONTROLS: StringName = &"controls"

# Tabs in order, with the settings keys each one lists, in order. The controls
# tab lists the camera and mouse sensitivity and inversion (settings of the
# gameplay section) too, because that is where players look for them.
const TABS := [
	{"id": &"audio", "keys": ["audio/master", "audio/music", "audio/sfx", "audio/voice", "audio/dread", "audio/ambience", "audio/ui"]},
	{"id": &"display", "keys": ["display/window_mode", "display/vsync", "display/max_fps", "display/retro_look", "display/retro_scale", "display/vertex_snap", "display/fov"]},
	{"id": &"comfort", "keys": [
		"comfort/camera_shake", "comfort/distortion", "comfort/warp", "comfort/chromatic", "comfort/ghosting",
		"comfort/vignette", "comfort/grain", "comfort/fov_effects", "comfort/uncanny_motion",
		"comfort/flash_reduction", "comfort/photosensitivity_mode", "comfort/haptics", "comfort/heartbeat_haptics"]},
	{"id": &"gameplay", "keys": ["gameplay/boss_vitals", "gameplay/guard_mode", "gameplay/lock_on_mode", "gameplay/skip_seen_cinematics"]},
	{"id": &"captions", "keys": ["captions/enabled", "captions/sound_captions", "captions/speaker_names", "captions/size", "captions/background_opacity"]},
	{"id": &"controls", "keys": ["gameplay/camera_sensitivity", "gameplay/mouse_sensitivity", "gameplay/camera_invert_x", "gameplay/camera_invert_y"]},
]

# How a number is shown: PERCENT (0-1 as 0-100%), DEGREES, MULTIPLIER (1.00×),
# FPS (0 = unlimited).
const FORMAT_PERCENT: StringName = &"percent"
const FORMAT_DEGREES: StringName = &"degrees"
const FORMAT_MULTIPLIER: StringName = &"multiplier"
const FORMAT_FPS: StringName = &"fps"

# Step of a slider, by key; a number setting not listed here steps by 0.05.
const STEPS := {
	"display/fov": 1.0,
	"display/max_fps": 10.0,
}

# Number formats, by key; a number setting not listed here is a percentage.
const FORMATS := {
	"display/fov": &"degrees",
	"display/max_fps": &"fps",
	"gameplay/camera_sensitivity": &"multiplier",
	"gameplay/mouse_sensitivity": &"multiplier",
	"captions/size": &"multiplier",
}

# Settings with a line of explanation, shown under the list while the row has
# focus. The text is the key HELP_<NAME> with the setting's name, for example
# SETTING_HELP_COMFORT_PHOTOSENSITIVITY_MODE.
const HELP_KEYS := [
	"display/retro_look",
	"display/retro_scale",
	"display/vertex_snap",
	"comfort/distortion",
	"comfort/fov_effects",
	"comfort/uncanny_motion",
	"comfort/flash_reduction",
	"comfort/photosensitivity_mode",
	"comfort/heartbeat_haptics",
	"gameplay/boss_vitals",
	"gameplay/guard_mode",
	"gameplay/lock_on_mode",
	"gameplay/skip_seen_cinematics",
	"captions/sound_captions",
]


# Translation keys the menu uses besides the row and tab texts.
const EXTRA_KEYS := [
	"SETTINGS_TITLE", "SETTINGS_RESET_TAB", "SETTINGS_CLOSE", "SETTINGS_PREVIEW",
	"SETTING_ON", "SETTING_OFF", "SETTING_FMT_PERCENT", "SETTING_FMT_DEGREES",
	"SETTING_FMT_MULTIPLIER", "SETTING_FMT_FPS", "SETTING_FPS_UNLIMITED",
	"CONTROLS_ACTION", "CONTROLS_KEYBOARD", "CONTROLS_GAMEPAD", "CONTROLS_RESET_ACTION",
	"CONTROLS_PRESS_INPUT", "CONTROLS_HELP", "CONTROLS_RESET_DONE", "CONTROLS_BOUND",
	"CONTROLS_TAKEN", "CONTROLS_SWAPPED", "CONTROLS_REFUSED", "CONTROLS_ACTION_RESET",
	"CAPTION_SAMPLE_SPEECH", "CAPTION_SAMPLE_SPEAKER", "CAPTION_SPEECH_NAMED",
]


static func tab_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for tab: Dictionary in TABS:
		out.append(tab["id"])
	return out


# Translation key of a tab's title.
static func tab_title_key(tab: StringName) -> String:
	return "SETTINGS_TAB_" + String(tab).to_upper()


# The rows of a tab, in order: Array of Dictionary, see row_for().
static func rows_for_tab(tab: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in TABS:
		if entry["id"] != tab:
			continue
		var keys: Array = entry["keys"]
		for key: Variant in keys:
			out.append(row_for(str(key)))
	return out


# One row: {"key", "kind" (Kind), "label" (translation key), "help" (key or ""),
# "min", "max", "step" (sliders), "format", "options" (Array of String, for
# OPTION rows), "default"}.
static func row_for(key: String) -> Dictionary:
	var spec: Dictionary = GameSettings.SPEC[key]
	var row: Dictionary = {
		"key": key,
		"label": label_key(key),
		"help": help_key(key) if HELP_KEYS.has(key) else "",
		"default": GameSettings.default_of(key),
		"format": &"",
		"min": 0.0,
		"max": 1.0,
		"step": 0.05,
		"options": [],
	}
	var type: int = spec["type"]
	match type:
		TYPE_BOOL:
			row["kind"] = Kind.TOGGLE
		TYPE_STRING:
			row["kind"] = Kind.OPTION
			row["options"] = (spec["options"] as Array).duplicate()
		_:
			row["kind"] = Kind.SLIDER
			row["min"] = float(spec["min"])
			row["max"] = float(spec["max"])
			row["step"] = float(STEPS.get(key, 0.05))
			row["format"] = StringName(str(FORMATS.get(key, "percent")))
	return row


# "audio/master" -> "SETTING_AUDIO_MASTER".
static func label_key(key: String) -> String:
	return "SETTING_" + key.replace("/", "_").to_upper()


static func help_key(key: String) -> String:
	return "SETTING_HELP_" + key.replace("/", "_").to_upper()


# "windowed" -> "SETTING_OPT_WINDOWED".
static func option_key(value: String) -> String:
	return "SETTING_OPT_" + value.to_upper()


# Every translation key the menu can show, for the test that checks the locale
# file has a line for each. Control actions and input names are in
# InputNames.all_keys().
static func all_text_keys() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for extra: String in EXTRA_KEYS:
		out.append(extra)
	for tab: StringName in tab_ids():
		out.append(tab_title_key(tab))
		for row: Dictionary in rows_for_tab(tab):
			out.append(str(row["label"]))
			if str(row["help"]) != "":
				out.append(str(row["help"]))
			var options: Array = row["options"]
			for value: Variant in options:
				out.append(option_key(str(value)))
	return out


# The text of a value in a row (a number with its unit, an option's name, on
# or off). `translate` is the function that turns a key into text, so tests can
# pass a plain one; the menu passes tr().
static func value_text(row: Dictionary, value: Variant, translate: Callable) -> String:
	var kind: int = row["kind"]
	match kind:
		Kind.TOGGLE:
			return str(translate.call("SETTING_ON" if bool(value) else "SETTING_OFF"))
		Kind.OPTION:
			return str(translate.call(option_key(str(value))))
	var number: float = float(value)
	var format: StringName = row["format"]
	match format:
		FORMAT_DEGREES:
			return str(translate.call("SETTING_FMT_DEGREES")) % roundi(number)
		FORMAT_MULTIPLIER:
			return str(translate.call("SETTING_FMT_MULTIPLIER")) % number
		FORMAT_FPS:
			if int(number) <= 0:
				return str(translate.call("SETTING_FPS_UNLIMITED"))
			return str(translate.call("SETTING_FMT_FPS")) % int(number)
	return str(translate.call("SETTING_FMT_PERCENT")) % roundi(number * 100.0)
