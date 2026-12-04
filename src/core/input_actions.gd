class_name InputActions
extends RefCounted
# Input action names and default bindings (technical design §4.12).
# Actions are registered in code at startup by the InputSetup autoload, so the
# defaults live in one reviewed place and remaps are stored in settings.
# Gameplay code reads actions through these constants, never raw keys.
# Guard and deflect share one button: a press opens the deflect window and
# holding past it becomes a guard (D-05).

const MOVE_LEFT: StringName = &"move_left"
const MOVE_RIGHT: StringName = &"move_right"
const MOVE_FORWARD: StringName = &"move_forward"
const MOVE_BACK: StringName = &"move_back"
const CAMERA_LEFT: StringName = &"camera_left"
const CAMERA_RIGHT: StringName = &"camera_right"
const CAMERA_UP: StringName = &"camera_up"
const CAMERA_DOWN: StringName = &"camera_down"
const ATTACK_LIGHT: StringName = &"attack_light"
const ATTACK_HEAVY: StringName = &"attack_heavy"
const GUARD: StringName = &"guard"
const DODGE: StringName = &"dodge"
const SPRINT: StringName = &"sprint"
const JUMP: StringName = &"jump"
const HEAL: StringName = &"heal"
const SPECIAL: StringName = &"special"
const LOCK_ON: StringName = &"lock_on"
const LOCK_SWITCH_LEFT: StringName = &"lock_switch_left"
const LOCK_SWITCH_RIGHT: StringName = &"lock_switch_right"
const INTERACT: StringName = &"interact"
const PAUSE: StringName = &"pause"
const SKIP: StringName = &"skip"
const DEBUG_OVERLAY: StringName = &"debug_overlay"
const DEBUG_SLOW_MOTION: StringName = &"debug_slow_motion"
const DEBUG_HIT_VOLUMES: StringName = &"debug_hit_volumes"

const STICK_DEADZONE: float = 0.2
const BUTTON_DEADZONE: float = 0.5


static func all_actions() -> Array[StringName]:
	var names: Array[StringName] = []
	for action: StringName in default_bindings().keys():
		names.append(action)
	return names


static func default_bindings() -> Dictionary:
	return {
		MOVE_LEFT: [key(KEY_A), joy_axis(JOY_AXIS_LEFT_X, -1.0)],
		MOVE_RIGHT: [key(KEY_D), joy_axis(JOY_AXIS_LEFT_X, 1.0)],
		MOVE_FORWARD: [key(KEY_W), joy_axis(JOY_AXIS_LEFT_Y, -1.0)],
		MOVE_BACK: [key(KEY_S), joy_axis(JOY_AXIS_LEFT_Y, 1.0)],
		CAMERA_LEFT: [joy_axis(JOY_AXIS_RIGHT_X, -1.0)],
		CAMERA_RIGHT: [joy_axis(JOY_AXIS_RIGHT_X, 1.0)],
		CAMERA_UP: [joy_axis(JOY_AXIS_RIGHT_Y, -1.0)],
		CAMERA_DOWN: [joy_axis(JOY_AXIS_RIGHT_Y, 1.0)],
		ATTACK_LIGHT: [mouse(MOUSE_BUTTON_LEFT), joy_button(JOY_BUTTON_RIGHT_SHOULDER)],
		ATTACK_HEAVY: [key(KEY_F), joy_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		GUARD: [mouse(MOUSE_BUTTON_RIGHT), joy_button(JOY_BUTTON_LEFT_SHOULDER)],
		DODGE: [key(KEY_SPACE), joy_button(JOY_BUTTON_B)],
		SPRINT: [key(KEY_SHIFT), joy_button(JOY_BUTTON_LEFT_STICK)],
		JUMP: [key(KEY_CTRL), joy_button(JOY_BUTTON_A)],
		HEAL: [key(KEY_R), joy_button(JOY_BUTTON_X)],
		SPECIAL: [key(KEY_Q), joy_button(JOY_BUTTON_Y)],
		LOCK_ON: [key(KEY_TAB), mouse(MOUSE_BUTTON_MIDDLE), joy_button(JOY_BUTTON_RIGHT_STICK)],
		LOCK_SWITCH_LEFT: [mouse(MOUSE_BUTTON_WHEEL_DOWN), joy_button(JOY_BUTTON_DPAD_LEFT)],
		LOCK_SWITCH_RIGHT: [mouse(MOUSE_BUTTON_WHEEL_UP), joy_button(JOY_BUTTON_DPAD_RIGHT)],
		INTERACT: [key(KEY_E), joy_button(JOY_BUTTON_DPAD_UP)],
		PAUSE: [key(KEY_ESCAPE), joy_button(JOY_BUTTON_START)],
		SKIP: [key(KEY_ENTER), joy_button(JOY_BUTTON_BACK)],
		DEBUG_OVERLAY: [key(KEY_F1)],
		DEBUG_SLOW_MOTION: [key(KEY_F2)],
		DEBUG_HIT_VOLUMES: [key(KEY_F3)],
	}


static func deadzone_for(action: StringName) -> float:
	if action in [MOVE_LEFT, MOVE_RIGHT, MOVE_FORWARD, MOVE_BACK, CAMERA_LEFT, CAMERA_RIGHT, CAMERA_UP, CAMERA_DOWN]:
		return STICK_DEADZONE
	return BUTTON_DEADZONE


static func key(code: Key) -> InputEventKey:
	var e: InputEventKey = InputEventKey.new()
	e.physical_keycode = code
	return e


static func mouse(button: MouseButton) -> InputEventMouseButton:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.button_index = button
	return e


static func joy_button(button: JoyButton) -> InputEventJoypadButton:
	var e: InputEventJoypadButton = InputEventJoypadButton.new()
	e.button_index = button
	return e


static func joy_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e: InputEventJoypadMotion = InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e


static func event_to_dict(event: InputEvent) -> Dictionary:
	# Serialises a binding for the settings file.
	if event is InputEventKey:
		var k: InputEventKey = event
		return {"type": "key", "code": int(k.physical_keycode)}
	if event is InputEventMouseButton:
		var m: InputEventMouseButton = event
		return {"type": "mouse", "button": int(m.button_index)}
	if event is InputEventJoypadButton:
		var b: InputEventJoypadButton = event
		return {"type": "joy_button", "button": int(b.button_index)}
	if event is InputEventJoypadMotion:
		var a: InputEventJoypadMotion = event
		return {"type": "joy_axis", "axis": int(a.axis), "value": a.axis_value}
	return {}


static func event_from_dict(data: Dictionary) -> InputEvent:
	# JSON numbers come back as floats, so every field is converted with int().
	var kind: String = str(data.get("type", ""))
	match kind:
		"key":
			return key(int(data.get("code", 0)) as Key)
		"mouse":
			return mouse(int(data.get("button", 0)) as MouseButton)
		"joy_button":
			return joy_button(int(data.get("button", 0)) as JoyButton)
		"joy_axis":
			return joy_axis(int(data.get("axis", 0)) as JoyAxis, float(data.get("value", 1.0)))
	return null
