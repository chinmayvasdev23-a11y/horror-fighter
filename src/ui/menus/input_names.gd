class_name InputNames
extends RefCounted
# Names of inputs and actions for the controls menu (build plan S4.10). Every
# name is a translation key; a key with no line in locale/en.po would show raw,
# so all_keys() lists them for a test. Gamepad buttons use Xbox names (A, B,
# X, Y); other pads map onto the same positions.

const PAD_BUTTONS := {
	JOY_BUTTON_A: "INPUT_PAD_A",
	JOY_BUTTON_B: "INPUT_PAD_B",
	JOY_BUTTON_X: "INPUT_PAD_X",
	JOY_BUTTON_Y: "INPUT_PAD_Y",
	JOY_BUTTON_BACK: "INPUT_PAD_BACK",
	JOY_BUTTON_START: "INPUT_PAD_START",
	JOY_BUTTON_LEFT_STICK: "INPUT_PAD_LEFT_STICK",
	JOY_BUTTON_RIGHT_STICK: "INPUT_PAD_RIGHT_STICK",
	JOY_BUTTON_LEFT_SHOULDER: "INPUT_PAD_LB",
	JOY_BUTTON_RIGHT_SHOULDER: "INPUT_PAD_RB",
	JOY_BUTTON_DPAD_UP: "INPUT_PAD_DPAD_UP",
	JOY_BUTTON_DPAD_DOWN: "INPUT_PAD_DPAD_DOWN",
	JOY_BUTTON_DPAD_LEFT: "INPUT_PAD_DPAD_LEFT",
	JOY_BUTTON_DPAD_RIGHT: "INPUT_PAD_DPAD_RIGHT",
}

# Axis -> [key for the negative direction, key for the positive one].
const PAD_AXES := {
	JOY_AXIS_LEFT_X: ["INPUT_PAD_LEFT_STICK_LEFT", "INPUT_PAD_LEFT_STICK_RIGHT"],
	JOY_AXIS_LEFT_Y: ["INPUT_PAD_LEFT_STICK_UP", "INPUT_PAD_LEFT_STICK_DOWN"],
	JOY_AXIS_RIGHT_X: ["INPUT_PAD_RIGHT_STICK_LEFT", "INPUT_PAD_RIGHT_STICK_RIGHT"],
	JOY_AXIS_RIGHT_Y: ["INPUT_PAD_RIGHT_STICK_UP", "INPUT_PAD_RIGHT_STICK_DOWN"],
	JOY_AXIS_TRIGGER_LEFT: ["INPUT_PAD_LT", "INPUT_PAD_LT"],
	JOY_AXIS_TRIGGER_RIGHT: ["INPUT_PAD_RT", "INPUT_PAD_RT"],
}

const MOUSE_BUTTONS := {
	MOUSE_BUTTON_LEFT: "INPUT_MOUSE_LEFT",
	MOUSE_BUTTON_RIGHT: "INPUT_MOUSE_RIGHT",
	MOUSE_BUTTON_MIDDLE: "INPUT_MOUSE_MIDDLE",
	MOUSE_BUTTON_WHEEL_UP: "INPUT_MOUSE_WHEEL_UP",
	MOUSE_BUTTON_WHEEL_DOWN: "INPUT_MOUSE_WHEEL_DOWN",
	MOUSE_BUTTON_XBUTTON1: "INPUT_MOUSE_BACK",
	MOUSE_BUTTON_XBUTTON2: "INPUT_MOUSE_FORWARD",
}


# Translation key of an action's name: "attack_light" -> "ACTION_ATTACK_LIGHT".
static func action_key(action: String) -> String:
	return "ACTION_" + action.to_upper()


# The text of a binding dictionary. `translate` turns a key into text (the
# menu passes tr()); an input with no name of its own gets a numbered one.
static func binding_text(binding: Dictionary, translate: Callable) -> String:
	var kind: String = str(binding.get("type", ""))
	match kind:
		"key":
			var code: int = int(binding.get("code", 0))
			var text: String = OS.get_keycode_string(code as Key)
			if text == "":
				return str(translate.call("INPUT_UNKNOWN"))
			return text
		"mouse":
			var button: int = int(binding.get("button", 0))
			if MOUSE_BUTTONS.has(button):
				return str(translate.call(MOUSE_BUTTONS[button]))
			return str(translate.call("INPUT_MOUSE_NUMBERED")) % button
		"joy_button":
			var pad_button: int = int(binding.get("button", 0))
			if PAD_BUTTONS.has(pad_button):
				return str(translate.call(PAD_BUTTONS[pad_button]))
			return str(translate.call("INPUT_PAD_NUMBERED")) % pad_button
		"joy_axis":
			var axis: int = int(binding.get("axis", 0))
			if PAD_AXES.has(axis):
				var names: Array = PAD_AXES[axis]
				return str(translate.call(names[0] if float(binding.get("value", 1.0)) < 0.0 else names[1]))
			return str(translate.call("INPUT_PAD_AXIS_NUMBERED")) % axis
	return str(translate.call("INPUT_UNKNOWN"))


# Every translation key the controls tab can show.
static func all_keys() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for action: StringName in RebindModel.remappable_actions():
		out.append(action_key(String(action)))
	for value: Variant in PAD_BUTTONS.values():
		out.append(str(value))
	for names: Variant in PAD_AXES.values():
		for entry: Variant in names:
			if not out.has(str(entry)):
				out.append(str(entry))
	for value: Variant in MOUSE_BUTTONS.values():
		out.append(str(value))
	for extra: String in ["INPUT_UNKNOWN", "INPUT_UNBOUND", "INPUT_MOUSE_NUMBERED", "INPUT_PAD_NUMBERED", "INPUT_PAD_AXIS_NUMBERED"]:
		out.append(extra)
	return out
