extends TestCase
# RebindModel: defaults, assigning inputs, swaps, refusals and what is stored.


func _key(code: int) -> Dictionary:
	return {"type": "key", "code": code}


func _mouse(button: int) -> Dictionary:
	return {"type": "mouse", "button": button}


func _pad(button: int) -> Dictionary:
	return {"type": "joy_button", "button": button}


func _axis(axis: int, value: float) -> Dictionary:
	return {"type": "joy_axis", "axis": axis, "value": value}


func _codes(bindings: Dictionary, action: String, family: StringName) -> Array:
	var out: Array = []
	for binding: Variant in RebindModel.bindings_in_family(bindings, action, family):
		var d: Dictionary = binding
		out.append(d)
	return out


func _first_code(bindings: Dictionary, action: String) -> int:
	var list: Array = _codes(bindings, action, RebindModel.FAMILY_KBM)
	if list.is_empty():
		return -1
	var first: Dictionary = list[0]
	return int(first.get("code", -1))


func test_debug_actions_are_not_remappable() -> void:
	var actions: Array[StringName] = RebindModel.remappable_actions()
	assert_false(actions.has(&"debug_overlay"))
	assert_false(actions.has(&"debug_hit_volumes"))
	assert_true(actions.has(&"dodge"))
	assert_true(actions.has(&"pause"))


func test_effective_bindings_without_remaps_are_the_defaults() -> void:
	var bindings: Dictionary = RebindModel.effective_bindings({})
	assert_eq(_first_code(bindings, "dodge"), int(KEY_SPACE))
	assert_true(RebindModel.to_remaps(bindings).is_empty())


func test_defaults_have_no_input_used_twice_and_no_empty_action() -> void:
	var bindings: Dictionary = RebindModel.default_bindings()
	assert_empty(RebindModel.unbound_actions(bindings))
	for raw_action: Variant in bindings.keys():
		var action: String = str(raw_action)
		var list: Array = bindings[raw_action]
		for entry: Variant in list:
			var binding: Dictionary = entry
			assert_eq(RebindModel.owner_of(bindings, binding, action), "", "%s shares an input" % action)


func test_remaps_replace_the_action_list_and_unknown_actions_are_ignored() -> void:
	var remaps: Dictionary = {"dodge": [_key(KEY_X)], "no_such_action": [_key(KEY_Y)]}
	var bindings: Dictionary = RebindModel.effective_bindings(remaps)
	assert_eq(_first_code(bindings, "dodge"), int(KEY_X))
	assert_false(bindings.has("no_such_action"))
	assert_eq(_codes(bindings, "dodge", RebindModel.FAMILY_PAD).size(), 0, "a remap replaces the whole list")


func test_assign_a_free_key_replaces_only_that_family() -> void:
	var start: Dictionary = RebindModel.default_bindings()
	var result: Dictionary = RebindModel.assign(start, "dodge", _key(KEY_X))
	assert_true(bool(result["ok"]))
	var bindings: Dictionary = result["bindings"]
	assert_eq(_first_code(bindings, "dodge"), int(KEY_X))
	assert_eq(_codes(bindings, "dodge", RebindModel.FAMILY_PAD).size(), 1, "the gamepad binding stays")
	assert_eq(str(result["taken_from"]), "")
	assert_eq(_first_code(start, "dodge"), int(KEY_SPACE), "the argument is not changed")


func test_assign_a_used_key_swaps_with_its_owner() -> void:
	var result: Dictionary = RebindModel.assign(RebindModel.default_bindings(), "dodge", _key(KEY_Q))
	assert_true(bool(result["ok"]))
	assert_eq(str(result["taken_from"]), "special")
	assert_true(bool(result["swapped"]))
	var bindings: Dictionary = result["bindings"]
	assert_eq(_first_code(bindings, "dodge"), int(KEY_Q))
	assert_eq(_first_code(bindings, "special"), int(KEY_SPACE), "special got the dodge key in return")
	assert_empty(RebindModel.unbound_actions(bindings))


func test_taking_a_key_from_an_owner_with_another_keyboard_input_does_not_swap() -> void:
	# lock_on has Tab and the middle mouse button, both in the keyboard family.
	var result: Dictionary = RebindModel.assign(RebindModel.default_bindings(), "dodge", _key(KEY_TAB))
	assert_true(bool(result["ok"]))
	assert_eq(str(result["taken_from"]), "lock_on")
	assert_false(bool(result["swapped"]), "lock_on keeps the mouse button, so it needs no swap")
	var bindings: Dictionary = result["bindings"]
	assert_eq(_codes(bindings, "lock_on", RebindModel.FAMILY_KBM).size(), 1)
	assert_eq(_first_code(bindings, "dodge"), int(KEY_TAB))


func test_refused_when_the_owner_would_have_nothing() -> void:
	# F1 is the only input of the debug overlay, and camera_up has no keyboard input to hand over.
	var start: Dictionary = RebindModel.default_bindings()
	var result: Dictionary = RebindModel.assign(start, "camera_up", _key(KEY_F1))
	assert_false(bool(result["ok"]))
	assert_eq(str(result["reason"]), "last_binding")
	assert_eq(RebindModel.to_remaps(result["bindings"]).size(), 0, "nothing changed")


func test_gamepad_axis_direction_matters() -> void:
	var start: Dictionary = RebindModel.default_bindings()
	assert_false(RebindModel.same_binding(_axis(JOY_AXIS_LEFT_X, -1.0), _axis(JOY_AXIS_LEFT_X, 1.0)))
	assert_true(RebindModel.same_binding(_axis(JOY_AXIS_LEFT_X, -0.9), _axis(JOY_AXIS_LEFT_X, -1.0)))
	assert_eq(RebindModel.owner_of(start, _axis(JOY_AXIS_LEFT_X, 1.0)), "move_right")
	var result: Dictionary = RebindModel.assign(start, "jump", _axis(JOY_AXIS_LEFT_X, 0.8))
	assert_true(bool(result["ok"]))
	var bindings: Dictionary = result["bindings"]
	var jump_pad: Array = _codes(bindings, "jump", RebindModel.FAMILY_PAD)
	var stored: Dictionary = jump_pad[0]
	assert_almost(float(stored["value"]), 1.0, 0.0001, "a stored axis binding is the direction only")


func test_same_key_in_another_family_is_not_a_clash() -> void:
	# Mouse button 1 and joypad button 1 are different inputs.
	assert_false(RebindModel.same_binding(_mouse(1), _pad(1)))
	assert_eq(RebindModel.owner_of(RebindModel.default_bindings(), _pad(JOY_BUTTON_A), "jump"), "")


func test_to_remaps_stores_only_changed_actions() -> void:
	var result: Dictionary = RebindModel.assign(RebindModel.default_bindings(), "dodge", _key(KEY_Q))
	var remaps: Dictionary = RebindModel.to_remaps(result["bindings"])
	assert_has(remaps, "dodge")
	assert_has(remaps, "special")
	assert_eq(remaps.size(), 2)
	# Stored and read back, the same bindings come out.
	var back: Dictionary = RebindModel.effective_bindings(remaps)
	assert_eq(_first_code(back, "dodge"), int(KEY_Q))
	assert_eq(_first_code(back, "special"), int(KEY_SPACE))


func test_reset_action_restores_defaults_and_hands_back_a_taken_input() -> void:
	var swapped: Dictionary = RebindModel.assign(RebindModel.default_bindings(), "dodge", _key(KEY_Q))["bindings"]
	var fresh: Dictionary = RebindModel.reset_action(swapped, "dodge")
	assert_eq(_first_code(fresh, "dodge"), int(KEY_SPACE))
	assert_eq(_first_code(fresh, "special"), int(KEY_Q), "special got its own key back")
	assert_empty(RebindModel.unbound_actions(fresh))
	assert_true(RebindModel.to_remaps(fresh).is_empty())


func test_many_assignments_keep_the_invariants() -> void:
	var bindings: Dictionary = RebindModel.default_bindings()
	var candidates: Array = [_key(KEY_A), _key(KEY_SPACE), _mouse(MOUSE_BUTTON_LEFT), _pad(JOY_BUTTON_A), _axis(JOY_AXIS_LEFT_X, 1.0), _key(KEY_F2), _pad(JOY_BUTTON_START)]
	for action: StringName in RebindModel.remappable_actions():
		for candidate: Variant in candidates:
			var result: Dictionary = RebindModel.assign(bindings, String(action), candidate)
			bindings = result["bindings"]
			assert_empty(RebindModel.unbound_actions(bindings), "after %s" % String(action))
	var seen: Dictionary = {}
	for raw_action: Variant in bindings.keys():
		var list: Array = bindings[raw_action]
		for entry: Variant in list:
			var binding: Dictionary = entry
			var id: String = "%s:%s:%s" % [str(binding.get("type")), str(binding.get("code", binding.get("button", binding.get("axis")))), str(signf(float(binding.get("value", 1.0))))]
			assert_false(seen.has(id), "input %s used twice" % id)
			seen[id] = true


func test_binding_from_event() -> void:
	var press: InputEventKey = InputEventKey.new()
	press.physical_keycode = KEY_X
	press.pressed = true
	assert_eq(int(RebindModel.binding_from_event(press).get("code", 0)), int(KEY_X))
	var echo: InputEventKey = InputEventKey.new()
	echo.physical_keycode = KEY_X
	echo.pressed = true
	echo.echo = true
	assert_true(RebindModel.binding_from_event(echo).is_empty(), "a held key repeating is not a new press")
	var release: InputEventKey = InputEventKey.new()
	release.physical_keycode = KEY_X
	assert_true(RebindModel.binding_from_event(release).is_empty())
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	assert_eq(str(RebindModel.binding_from_event(click).get("type")), "mouse")
	var small: InputEventJoypadMotion = InputEventJoypadMotion.new()
	small.axis = JOY_AXIS_LEFT_X
	small.axis_value = 0.3
	assert_true(RebindModel.binding_from_event(small).is_empty(), "a small stick movement is not a choice")
	small.axis_value = -0.9
	var heard: Dictionary = RebindModel.binding_from_event(small)
	assert_almost(float(heard.get("value", 0.0)), -1.0)
	var pad_press: InputEventJoypadButton = InputEventJoypadButton.new()
	pad_press.button_index = JOY_BUTTON_Y
	pad_press.pressed = true
	assert_eq(str(RebindModel.binding_from_event(pad_press).get("type")), "joy_button")
