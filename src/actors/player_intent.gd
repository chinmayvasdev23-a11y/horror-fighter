class_name PlayerIntent
extends RefCounted
# One tick of player input as data, so the player brain can be driven by the
# real devices or by a script in tests. move: x = right, y = forward (stick
# up). pressed holds actions pressed since the last tick; held holds actions
# currently down.

var move: Vector2 = Vector2.ZERO
var look: Vector2 = Vector2.ZERO
var pressed: Dictionary = {}
var held: Dictionary = {}


func press(action: StringName) -> void:
	pressed[action] = true
	held[action] = true


func hold(action: StringName, down: bool = true) -> void:
	if down:
		held[action] = true
	else:
		held.erase(action)


func is_pressed(action: StringName) -> bool:
	return pressed.has(action)


func is_held(action: StringName) -> bool:
	return held.has(action)


func clear_presses() -> void:
	pressed.clear()


func clear_all() -> void:
	pressed.clear()
	held.clear()
	move = Vector2.ZERO
	look = Vector2.ZERO


func read_from_devices() -> void:
	# Polls the Input singleton; call once per physics tick.
	move = Input.get_vector(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT, InputActions.MOVE_BACK, InputActions.MOVE_FORWARD)
	look = Input.get_vector(InputActions.CAMERA_LEFT, InputActions.CAMERA_RIGHT, InputActions.CAMERA_DOWN, InputActions.CAMERA_UP)
	for action: StringName in InputActions.all_actions():
		if Input.is_action_just_pressed(action):
			pressed[action] = true
		if Input.is_action_pressed(action):
			held[action] = true
		else:
			held.erase(action)
