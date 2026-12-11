class_name RebindModel
extends RefCounted
# Pure logic of the controls menu (build plan S4.10): which actions can be
# remapped, what each is bound to, and what happens when a binding moves.
# Bindings are dictionaries in the settings format (InputActions.event_to_dict),
# so everything here works without an InputMap or a scene tree.
# Two families: keyboard and mouse ("kbm"), and gamepad ("pad"). Assigning an
# input replaces the action's bindings of that family with the one input.
# An input belongs to one action at a time within its family: taking it from
# another action gives that action the target's old input (a swap), and if
# that would leave the other action with nothing at all, nothing changes.

const FAMILY_KBM: StringName = &"kbm"
const FAMILY_PAD: StringName = &"pad"

# Debug actions are not remappable.
const HIDDEN_ACTIONS := [
	&"debug_overlay",
	&"debug_slow_motion",
	&"debug_hit_volumes",
]

# A gamepad axis counts as pressed past this value while listening.
const AXIS_LISTEN_THRESHOLD: float = 0.6


# The actions shown in the menu, in the order of InputActions.
static func remappable_actions() -> Array[StringName]:
	var out: Array[StringName] = []
	for action: StringName in InputActions.all_actions():
		if not HIDDEN_ACTIONS.has(action):
			out.append(action)
	return out


# The default binding of every action, as dictionaries.
static func default_bindings() -> Dictionary:
	var out: Dictionary = {}
	var defaults: Dictionary = InputActions.default_bindings()
	for action: StringName in defaults.keys():
		var list: Array = []
		var events: Array = defaults[action]
		for event: InputEvent in events:
			list.append(InputActions.event_to_dict(event))
		out[String(action)] = list
	return out


# Defaults with the saved remaps laid over them (an action in remaps replaces
# its whole default list, as InputSetup.apply_remaps does). Unknown actions in
# remaps are ignored.
static func effective_bindings(remaps: Dictionary) -> Dictionary:
	var out: Dictionary = default_bindings()
	for raw_action: Variant in remaps.keys():
		var action: String = str(raw_action)
		if not out.has(action):
			continue
		var entries: Variant = remaps[raw_action]
		if not entries is Array:
			continue
		var list: Array = []
		for entry: Variant in entries:
			if entry is Dictionary and not (entry as Dictionary).is_empty():
				list.append((entry as Dictionary).duplicate())
		out[action] = list
	return out


# What to store in controls/remaps: only the actions that differ from the
# default, so a changed default in a later version still reaches players who
# never touched that action.
static func to_remaps(bindings: Dictionary) -> Dictionary:
	var defaults: Dictionary = default_bindings()
	var out: Dictionary = {}
	for raw_action: Variant in bindings.keys():
		var action: String = str(raw_action)
		if not defaults.has(action):
			continue
		var list: Array = bindings[raw_action]
		if not _same_list(list, defaults[action]):
			out[action] = list.duplicate(true)
	return out


static func family_of(binding: Dictionary) -> StringName:
	var kind: String = str(binding.get("type", ""))
	if kind == "key" or kind == "mouse":
		return FAMILY_KBM
	if kind == "joy_button" or kind == "joy_axis":
		return FAMILY_PAD
	return &""


# True when two bindings are the same input. A gamepad axis is the same input
# when it is the same axis in the same direction.
static func same_binding(a: Dictionary, b: Dictionary) -> bool:
	var kind: String = str(a.get("type", ""))
	if kind != str(b.get("type", "")):
		return false
	match kind:
		"key":
			return int(a.get("code", 0)) == int(b.get("code", 0))
		"mouse", "joy_button":
			return int(a.get("button", 0)) == int(b.get("button", 0))
		"joy_axis":
			return int(a.get("axis", 0)) == int(b.get("axis", 0)) and signf(float(a.get("value", 1.0))) == signf(float(b.get("value", 1.0)))
	return false


# The bindings of one action in one family.
static func bindings_in_family(bindings: Dictionary, action: String, family: StringName) -> Array:
	var out: Array = []
	var list: Array = bindings.get(action, [])
	for binding: Variant in list:
		if binding is Dictionary and family_of(binding) == family:
			out.append(binding)
	return out


# The action (other than `except`) that already uses this input, or "".
static func owner_of(bindings: Dictionary, binding: Dictionary, except: String = "") -> String:
	var family: StringName = family_of(binding)
	for raw_action: Variant in bindings.keys():
		var action: String = str(raw_action)
		if action == except:
			continue
		for other: Variant in bindings_in_family(bindings, action, family):
			if same_binding(other, binding):
				return action
	return ""


# Binds `binding` to `action`. Returns {"ok": bool, "bindings": Dictionary,
# "taken_from": String, "swapped": bool, "reason": String}. `bindings` is a new
# dictionary (the argument is not changed). taken_from is the action that lost
# the input ("" when it was free); swapped says that action received the
# target's old input in return. On refusal ok is false, bindings is the
# argument's copy and reason says why ("invalid", "last_binding").
static func assign(bindings: Dictionary, action: String, binding: Dictionary) -> Dictionary:
	var result: Dictionary = {"ok": false, "bindings": bindings.duplicate(true), "taken_from": "", "swapped": false, "reason": ""}
	var family: StringName = family_of(binding)
	if family == &"" or not bindings.has(action) or HIDDEN_ACTIONS.has(StringName(action)):
		result["reason"] = "invalid"
		return result
	var work: Dictionary = bindings.duplicate(true)
	var old_in_family: Array = bindings_in_family(work, action, family)
	var taken_from: String = owner_of(work, binding, action)
	if taken_from != "":
		# Take the input from its owner; give the owner the target's old input.
		var kept: Array = []
		for other: Variant in work[taken_from]:
			var other_binding: Dictionary = other
			if family_of(other_binding) == family and same_binding(other_binding, binding):
				continue
			kept.append(other_binding)
		var swapped: bool = false
		if bindings_in_family(_wrap(taken_from, kept), taken_from, family).is_empty() and not old_in_family.is_empty():
			var given: Dictionary = old_in_family[0]
			kept.append(given.duplicate())
			swapped = true
		if kept.is_empty():
			result["reason"] = "last_binding"
			return result
		work[taken_from] = kept
		result["swapped"] = swapped
	# Replace the target's bindings of this family with the new one.
	var rest: Array = []
	for existing: Variant in work[action]:
		if family_of(existing) != family:
			rest.append(existing)
	var fresh: Dictionary = binding.duplicate()
	if family == FAMILY_PAD and str(fresh.get("type", "")) == "joy_axis":
		fresh["value"] = signf(float(fresh.get("value", 1.0)))
	if family == FAMILY_KBM:
		rest.insert(0, fresh)
	else:
		rest.append(fresh)
	work[action] = rest
	result["ok"] = true
	result["bindings"] = work
	result["taken_from"] = taken_from
	return result


# Puts one action back to its default bindings. An input the defaults give it
# that another action now uses is taken back from that action, which gets its
# own default back when that leaves it with nothing in the family.
static func reset_action(bindings: Dictionary, action: String) -> Dictionary:
	var defaults: Dictionary = default_bindings()
	var work: Dictionary = bindings.duplicate(true)
	if not defaults.has(action):
		return work
	work[action] = (defaults[action] as Array).duplicate(true)
	for family: StringName in [FAMILY_KBM, FAMILY_PAD]:
		for binding: Variant in bindings_in_family(work, action, family):
			var other: String = owner_of(work, binding, action)
			if other == "":
				continue
			var kept: Array = []
			for entry: Variant in work[other]:
				var entry_binding: Dictionary = entry
				if family_of(entry_binding) == family and same_binding(entry_binding, binding):
					continue
				kept.append(entry_binding)
			if bindings_in_family(_wrap(other, kept), other, family).is_empty():
				for default_entry: Variant in bindings_in_family(defaults, other, family):
					if owner_of(work, default_entry, other) == "" or owner_of(work, default_entry, other) == action:
						kept.append(default_entry)
			work[other] = kept
	return work


# Actions whose input list is empty (should never happen; for tests and checks).
static func unbound_actions(bindings: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for action: StringName in remappable_actions():
		var list: Array = bindings.get(String(action), [])
		if list.is_empty():
			out.append(String(action))
	return out


# A binding as a binding dictionary from an input event heard while listening,
# or {} when the event is not something to bind (releases, key repeats, small
# stick movements, the wheel's release).
static func binding_from_event(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var key: InputEventKey = event
		if not key.pressed or key.echo:
			return {}
		var code: int = int(key.physical_keycode)
		if code == 0:
			code = int(key.keycode)
		if code == 0:
			return {}
		return {"type": "key", "code": code}
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		if not mouse.pressed:
			return {}
		return {"type": "mouse", "button": int(mouse.button_index)}
	if event is InputEventJoypadButton:
		var pad: InputEventJoypadButton = event
		if not pad.pressed:
			return {}
		return {"type": "joy_button", "button": int(pad.button_index)}
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event
		if absf(motion.axis_value) < AXIS_LISTEN_THRESHOLD:
			return {}
		return {"type": "joy_axis", "axis": int(motion.axis), "value": signf(motion.axis_value)}
	return {}


static func _wrap(action: String, list: Array) -> Dictionary:
	return {action: list}


# The same inputs, in any order.
static func _same_list(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for entry: Variant in a:
		var left: Dictionary = entry
		var found: bool = false
		for other: Variant in b:
			var right: Dictionary = other
			if same_binding(left, right):
				found = true
				break
		if not found:
			return false
	return true
