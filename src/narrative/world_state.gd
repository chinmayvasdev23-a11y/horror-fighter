class_name WorldState
extends RefCounted
# What the story can ask about (technical design §11.2). Three kinds of fact:
#
#   run variables      reset with every run (flags, counters, choices, devices);
#   profile variables  kept between runs (flags, counters, the codex, choices);
#   derived facts      copied in from the run each time it changes: the boss
#                      being fought, the bosses defeated in order, each boss's
#                      latest outcome, the playthrough and the run length.
#
# This class is plain data and rules. It does not read RunPlan, the save files
# or EventBus; whoever runs the story pushes facts in (RunService for the run,
# the codex when an entry is seen) and saves the two dictionaries it hands out.
# Predicates read it through the query functions below.
#
# Variables hold a number (int or float) or a bool. A flag is a bool variable
# set to true. A variable that was never set reads as 0 (false for a flag), so
# a storylet can test "kills >= 3" before anything has counted.

enum Scope { RUN, PROFILE }

const MAX_NAME_LENGTH: int = 64

# Run scope.
var run_vars: Dictionary = {}
# Choice id (StringName) -> option id (StringName), the latest option taken.
var run_choices: Dictionary = {}
# Device id (StringName) -> true, once found (revealed) or used this run.
var devices_found: Dictionary = {}
var devices_used: Dictionary = {}

# Profile scope.
var profile_vars: Dictionary = {}
var profile_choices: Dictionary = {}
# Codex entry key (StringName) -> true. Keys name storylets seen, pairs seen
# (see pair_key) and endings reached; the codex step decides the spelling.
var codex: Dictionary = {}

# Derived facts, set by the run.
var current_boss: StringName = &""
var defeated: Array[StringName] = []
# Boss id (StringName) -> the outcome of its latest fight (StringName).
var outcomes: Dictionary = {}
var last_outcome: StringName = &""
var playthrough: int = 1
var run_length: int = 0

# Boss id (StringName) -> tags (PackedStringArray), for tags_shared().
var _boss_tags: Dictionary = {}


static func pair_key(from_boss: StringName, to_boss: StringName) -> StringName:
	# The codex key of "the player has seen the transition from A to B".
	return StringName("pair:%s>%s" % [from_boss, to_boss])


static func valid_name(text: StringName) -> bool:
	return text != &"" and String(text).length() <= MAX_NAME_LENGTH


# --- Variables and flags ----------------------------------------------------

func set_var(name_id: StringName, amount: Variant, scope: Scope = Scope.RUN) -> bool:
	# Returns false (and changes nothing) for a bad name or a value that is not
	# a number or a bool.
	if not valid_name(name_id):
		return false
	var kind: int = typeof(amount)
	if kind != TYPE_INT and kind != TYPE_FLOAT and kind != TYPE_BOOL:
		return false
	_vars_of(scope)[name_id] = amount
	return true


func add_to_var(name_id: StringName, delta: float, scope: Scope = Scope.RUN) -> bool:
	# Adds to a number variable (a bool counts as 0 or 1; a missing one as 0).
	# An int stays an int when the delta is whole.
	if not valid_name(name_id):
		return false
	var current: float = _number_in(_vars_of(scope), name_id)
	var total: float = current + delta
	if is_equal_approx(total, roundf(total)) and is_equal_approx(delta, roundf(delta)):
		_vars_of(scope)[name_id] = int(roundf(total))
	else:
		_vars_of(scope)[name_id] = total
	return true


func set_flag(name_id: StringName, scope: Scope = Scope.RUN) -> bool:
	return set_var(name_id, true, scope)


func clear_flag(name_id: StringName, scope: Scope = Scope.RUN) -> void:
	_vars_of(scope).erase(name_id)


func has_flag(name_id: StringName) -> bool:
	# True when the flag is set. Like var_value, the run variable wins when
	# there is one (so a run can set a profile flag to false for this run),
	# otherwise the profile decides.
	if run_vars.has(name_id):
		return _truthy_in(run_vars, name_id)
	return _truthy_in(profile_vars, name_id)


func var_value(name_id: StringName) -> float:
	# The number a VAR_COMPARE sees: the run variable when there is one,
	# otherwise the profile variable, otherwise 0. A bool reads as 0 or 1.
	if run_vars.has(name_id):
		return _number_in(run_vars, name_id)
	return _number_in(profile_vars, name_id)


func has_var(name_id: StringName) -> bool:
	return run_vars.has(name_id) or profile_vars.has(name_id)


# --- Choices ----------------------------------------------------------------

func record_choice(choice_id: StringName, option_id: StringName, scope: Scope = Scope.RUN) -> bool:
	if not valid_name(choice_id) or not valid_name(option_id):
		return false
	var table: Dictionary = run_choices if scope == Scope.RUN else profile_choices
	table[choice_id] = option_id
	return true


func choice_made(choice_id: StringName, option_id: StringName = &"") -> bool:
	# With an empty option: any option of this choice. Checks the run, then the
	# profile.
	for table: Dictionary in [run_choices, profile_choices]:
		if not table.has(choice_id):
			continue
		if option_id == &"" or StringName(table[choice_id]) == option_id:
			return true
	return false


# --- Codex ------------------------------------------------------------------

func mark_codex_seen(key: StringName) -> bool:
	if not valid_name(key):
		return false
	codex[key] = true
	return true


func codex_seen(key: StringName) -> bool:
	return codex.has(key)


# --- Devices (v2) -----------------------------------------------------------

func mark_device_found(device_id: StringName) -> bool:
	if not valid_name(device_id):
		return false
	devices_found[device_id] = true
	return true


func mark_device_used(device_id: StringName) -> bool:
	# Using a device also finds it.
	if not valid_name(device_id):
		return false
	devices_used[device_id] = true
	devices_found[device_id] = true
	return true


func device_found(device_id: StringName) -> bool:
	return devices_found.has(device_id)


func device_used(device_id: StringName) -> bool:
	return devices_used.has(device_id)


# --- Derived facts ----------------------------------------------------------

func begin_boss(boss_id: StringName) -> void:
	current_boss = boss_id


func finish_boss(boss_id: StringName, outcome_id: StringName, victory: bool) -> void:
	# Records the outcome of a fight. A victory also adds the boss to the
	# defeated list (once). A defeat is another attempt (D-46), so the boss
	# stays out of the list; its latest outcome is still recorded.
	if boss_id == &"":
		return
	outcomes[boss_id] = outcome_id
	last_outcome = outcome_id
	if victory and not defeated.has(boss_id):
		defeated.append(boss_id)
	if current_boss == boss_id:
		current_boss = &""


func is_defeated(boss_id: StringName) -> bool:
	return defeated.has(boss_id)


func outcome_of(boss_id: StringName) -> StringName:
	return StringName(outcomes.get(boss_id, &""))


func last_defeated() -> StringName:
	if defeated.is_empty():
		return &""
	return defeated[defeated.size() - 1]


func progress() -> float:
	# 0 at the start of the run, 1 when the last boss is down.
	if run_length <= 0:
		return 0.0
	return clampf(float(defeated.size()) / float(run_length), 0.0, 1.0)


func set_boss_tags(boss_id: StringName, tags: PackedStringArray) -> void:
	_boss_tags[boss_id] = tags


func boss_tags(boss_id: StringName) -> PackedStringArray:
	var found: Variant = _boss_tags.get(boss_id, null)
	if found is PackedStringArray:
		return found
	return PackedStringArray()


func shared_tags(boss_a: StringName, boss_b: StringName) -> PackedStringArray:
	var shared: PackedStringArray = PackedStringArray()
	var tags_b: PackedStringArray = boss_tags(boss_b)
	for tag: String in boss_tags(boss_a):
		if tags_b.has(tag) and not shared.has(tag):
			shared.append(tag)
	return shared


func start_run(length: int, playthrough_index: int) -> void:
	# A new run: forget everything that belongs to the previous one.
	run_vars.clear()
	run_choices.clear()
	devices_found.clear()
	devices_used.clear()
	current_boss = &""
	defeated.clear()
	outcomes.clear()
	last_outcome = &""
	run_length = length
	playthrough = playthrough_index


# --- Saving -----------------------------------------------------------------
# JSON stores every number as a float and every key as a String, so loading
# converts back: keys to StringName, whole floats to int.

func run_to_dict() -> Dictionary:
	var defeated_list: Array = []
	for boss_id: StringName in defeated:
		defeated_list.append(String(boss_id))
	return {
		"vars": _stringify(run_vars),
		"choices": _stringify(run_choices),
		"devices_found": _keys_to_list(devices_found),
		"devices_used": _keys_to_list(devices_used),
		"current_boss": String(current_boss),
		"defeated": defeated_list,
		"outcomes": _stringify(outcomes),
		"last_outcome": String(last_outcome),
		"playthrough": playthrough,
		"run_length": run_length,
	}


func load_run_dict(data: Dictionary) -> void:
	# Missing or malformed fields keep their empty values.
	start_run(0, 1)
	run_vars = _load_vars(data.get("vars", {}))
	run_choices = _load_names(data.get("choices", {}))
	devices_found = _load_set(data.get("devices_found", []))
	devices_used = _load_set(data.get("devices_used", []))
	current_boss = StringName(str(data.get("current_boss", "")))
	var defeated_raw: Variant = data.get("defeated", [])
	if defeated_raw is Array:
		for entry: Variant in defeated_raw:
			var boss_id: StringName = StringName(str(entry))
			if boss_id != &"" and not defeated.has(boss_id):
				defeated.append(boss_id)
	outcomes = _load_names(data.get("outcomes", {}))
	last_outcome = StringName(str(data.get("last_outcome", "")))
	playthrough = maxi(_whole(data.get("playthrough", 1), 1), 1)
	run_length = maxi(_whole(data.get("run_length", 0), 0), 0)


func profile_to_dict() -> Dictionary:
	return {
		"vars": _stringify(profile_vars),
		"choices": _stringify(profile_choices),
		"codex": _keys_to_list(codex),
	}


func load_profile_dict(data: Dictionary) -> void:
	profile_vars = _load_vars(data.get("vars", {}))
	profile_choices = _load_names(data.get("choices", {}))
	codex = _load_set(data.get("codex", []))


# --- Internals --------------------------------------------------------------

func _vars_of(scope: Scope) -> Dictionary:
	return run_vars if scope == Scope.RUN else profile_vars


static func _number_in(table: Dictionary, name_id: StringName) -> float:
	var found: Variant = table.get(name_id, 0)
	match typeof(found):
		TYPE_BOOL:
			return 1.0 if found else 0.0
		TYPE_INT, TYPE_FLOAT:
			return float(found)
	return 0.0


static func _truthy_in(table: Dictionary, name_id: StringName) -> bool:
	var found: Variant = table.get(name_id, false)
	match typeof(found):
		TYPE_BOOL:
			return found
		TYPE_INT, TYPE_FLOAT:
			return float(found) != 0.0
	return false


static func _whole(raw: Variant, fallback: int) -> int:
	if raw is int or raw is float:
		return int(raw)
	return fallback


static func _stringify(table: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in table:
		var entry: Variant = table[key]
		out[String(key)] = String(entry) if entry is StringName else entry
	return out


static func _keys_to_list(table: Dictionary) -> Array:
	var out: Array = []
	for key: Variant in table:
		out.append(String(key))
	out.sort()
	return out


static func _load_vars(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not raw is Dictionary:
		return out
	var source: Dictionary = raw
	for key: Variant in source:
		var entry: Variant = source[key]
		var name_id: StringName = StringName(str(key))
		if not valid_name(name_id):
			continue
		if entry is bool:
			out[name_id] = entry
		elif entry is int:
			out[name_id] = entry
		elif entry is float:
			var number: float = entry
			out[name_id] = int(number) if is_equal_approx(number, roundf(number)) and absf(number) < 9.0e15 else number
	return out


static func _load_names(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not raw is Dictionary:
		return out
	var source: Dictionary = raw
	for key: Variant in source:
		var name_id: StringName = StringName(str(key))
		var entry_id: StringName = StringName(str(source[key]))
		if valid_name(name_id) and entry_id != &"":
			out[name_id] = entry_id
	return out


static func _load_set(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not raw is Array:
		return out
	var source: Array = raw
	for entry: Variant in source:
		var name_id: StringName = StringName(str(entry))
		if valid_name(name_id):
			out[name_id] = true
	return out
