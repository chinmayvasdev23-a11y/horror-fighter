extends TestCase


func test_every_action_is_registered() -> void:
	for action: StringName in InputActions.all_actions():
		assert_true(InputMap.has_action(action), "action %s registered" % action)
		assert_not_empty(InputMap.action_get_events(action), "action %s has bindings" % action)


func test_binding_round_trip() -> void:
	var events: Array[InputEvent] = [
		InputActions.key(KEY_Q),
		InputActions.mouse(MOUSE_BUTTON_RIGHT),
		InputActions.joy_button(JOY_BUTTON_Y),
		InputActions.joy_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0),
	]
	for e: InputEvent in events:
		var d: Dictionary = InputActions.event_to_dict(e)
		var json_round: Variant = JSON.parse_string(JSON.stringify(d))
		var back: InputEvent = InputActions.event_from_dict(json_round)
		assert_not_null(back)
		assert_eq(InputActions.event_to_dict(back), d)


func test_unknown_binding_returns_null() -> void:
	assert_null(InputActions.event_from_dict({"type": "theremin"}))
