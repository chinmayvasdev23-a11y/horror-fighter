extends Node
# Autoload "InputSetup": registers input actions with their default bindings
# and applies remaps saved in settings (controls/remaps).

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	register_defaults()
	var remaps: Variant = SettingsService.get_value("controls/remaps")
	if remaps is Dictionary and not remaps.is_empty():
		apply_remaps(remaps)
	SettingsService.changed.connect(_on_setting_changed)


func _on_setting_changed(key: String, value: Variant) -> void:
	if key == "controls/remaps" and value is Dictionary:
		register_defaults()
		apply_remaps(value)


func register_defaults() -> void:
	var bindings: Dictionary = InputActions.default_bindings()
	for action: StringName in bindings.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, InputActions.deadzone_for(action))
		InputMap.action_erase_events(action)
		for event: InputEvent in bindings[action]:
			InputMap.action_add_event(action, event)


func apply_remaps(remaps: Dictionary) -> void:
	# remaps: action name -> Array of binding dictionaries (see
	# InputActions.event_to_dict). Unknown actions are ignored.
	for raw_action: Variant in remaps.keys():
		var action: StringName = StringName(str(raw_action))
		if not InputMap.has_action(action):
			continue
		var entries: Variant = remaps[raw_action]
		if not entries is Array:
			continue
		InputMap.action_erase_events(action)
		for entry: Variant in entries:
			if entry is Dictionary:
				var event: InputEvent = InputActions.event_from_dict(entry)
				if event != null:
					InputMap.action_add_event(action, event)


func current_bindings() -> Dictionary:
	var out: Dictionary = {}
	for action: StringName in InputActions.all_actions():
		var list: Array = []
		for event: InputEvent in InputMap.action_get_events(action):
			var d: Dictionary = InputActions.event_to_dict(event)
			if not d.is_empty():
				list.append(d)
		out[String(action)] = list
	return out
