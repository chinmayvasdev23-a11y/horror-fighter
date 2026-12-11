extends TestCase
# SettingsMenuModel and InputNames: every setting has a row, ranges agree with
# the schema, values read well, and every translation key has an English line.

var _po_keys: Dictionary = {}


func before_each() -> void:
	_po_keys.clear()
	var file: FileAccess = FileAccess.open("res://locale/en.po", FileAccess.READ)
	if file == null:
		return
	while not file.eof_reached():
		var line: String = file.get_line().strip_edges()
		if line.begins_with("msgid \"") and line != "msgid \"\"":
			_po_keys[line.substr(7, line.length() - 8)] = true


func _fake_tr(key: String) -> String:
	var table: Dictionary = {
		"SETTING_ON": "On", "SETTING_OFF": "Off",
		"SETTING_FMT_PERCENT": "%d%%", "SETTING_FMT_DEGREES": "%d°",
		"SETTING_FMT_MULTIPLIER": "%.2f×", "SETTING_FMT_FPS": "%d fps",
		"SETTING_FPS_UNLIMITED": "Unlimited",
	}
	return str(table.get(key, key))


func test_every_setting_has_exactly_one_row() -> void:
	var seen: Dictionary = {}
	for tab: StringName in SettingsMenuModel.tab_ids():
		for row: Dictionary in SettingsMenuModel.rows_for_tab(tab):
			var key: String = row["key"]
			assert_false(seen.has(key), "%s listed twice" % key)
			seen[key] = true
	for raw_key: Variant in GameSettings.SPEC.keys():
		var key: String = str(raw_key)
		if key == "controls/remaps":
			continue
		assert_true(seen.has(key), "%s has no row in the menu" % key)
	assert_false(seen.has("controls/remaps"))


func test_rows_follow_the_schema() -> void:
	for tab: StringName in SettingsMenuModel.tab_ids():
		for row: Dictionary in SettingsMenuModel.rows_for_tab(tab):
			var key: String = row["key"]
			var spec: Dictionary = GameSettings.SPEC[key]
			var kind: int = row["kind"]
			match kind:
				SettingsMenuModel.Kind.TOGGLE:
					assert_eq(int(spec["type"]), TYPE_BOOL, key)
				SettingsMenuModel.Kind.OPTION:
					var options: Array = row["options"]
					assert_eq(options, spec["options"], key)
					assert_has(options, row["default"], key)
				_:
					assert_almost(float(row["min"]), float(spec["min"]), 0.0001, key)
					assert_almost(float(row["max"]), float(spec["max"]), 0.0001, key)
					var step: float = row["step"]
					assert_gt(step, 0.0, key)
					# The slider must be able to reach both ends of the range.
					var steps: float = (float(row["max"]) - float(row["min"])) / step
					assert_almost(steps, roundf(steps), 0.001, "%s: range is not a whole number of steps" % key)


func test_help_keys_belong_to_settings() -> void:
	for key: String in SettingsMenuModel.HELP_KEYS:
		assert_true(GameSettings.has_key(key), key)


func test_every_text_key_has_an_english_line() -> void:
	assert_not_empty(_po_keys, "locale/en.po could not be read")
	var wanted: PackedStringArray = SettingsMenuModel.all_text_keys()
	wanted.append_array(InputNames.all_keys())
	assert_gt(float(wanted.size()), 100.0)
	for key: String in wanted:
		assert_true(_po_keys.has(key), "%s has no line in locale/en.po" % key)


func test_value_text() -> void:
	var tr_fn: Callable = Callable(self, "_fake_tr")
	assert_eq(SettingsMenuModel.value_text(SettingsMenuModel.row_for("audio/master"), 0.75, tr_fn), "75%")
	assert_eq(SettingsMenuModel.value_text(SettingsMenuModel.row_for("display/fov"), 70.0, tr_fn), "70°")
	assert_eq(SettingsMenuModel.value_text(SettingsMenuModel.row_for("display/max_fps"), 0, tr_fn), "Unlimited")
	assert_eq(SettingsMenuModel.value_text(SettingsMenuModel.row_for("display/max_fps"), 120, tr_fn), "120 fps")
	assert_eq(SettingsMenuModel.value_text(SettingsMenuModel.row_for("captions/size"), 1.25, tr_fn), "1.25×")
	assert_eq(SettingsMenuModel.value_text(SettingsMenuModel.row_for("display/vsync"), true, tr_fn), "On")
	assert_eq(SettingsMenuModel.value_text(SettingsMenuModel.row_for("comfort/flash_reduction"), false, tr_fn), "Off")
	assert_eq(SettingsMenuModel.value_text(SettingsMenuModel.row_for("gameplay/guard_mode"), "hold", tr_fn), "SETTING_OPT_HOLD")


func test_key_names() -> void:
	assert_eq(SettingsMenuModel.label_key("comfort/photosensitivity_mode"), "SETTING_COMFORT_PHOTOSENSITIVITY_MODE")
	assert_eq(SettingsMenuModel.help_key("display/retro_look"), "SETTING_HELP_DISPLAY_RETRO_LOOK")
	assert_eq(InputNames.action_key("attack_light"), "ACTION_ATTACK_LIGHT")


func test_input_names() -> void:
	var tr_fn: Callable = Callable(self, "_fake_tr")
	assert_eq(InputNames.binding_text({"type": "key", "code": int(KEY_SPACE)}, tr_fn), OS.get_keycode_string(KEY_SPACE))
	assert_eq(InputNames.binding_text({"type": "mouse", "button": int(MOUSE_BUTTON_LEFT)}, tr_fn), "INPUT_MOUSE_LEFT")
	assert_eq(InputNames.binding_text({"type": "joy_button", "button": int(JOY_BUTTON_A)}, tr_fn), "INPUT_PAD_A")
	assert_eq(InputNames.binding_text({"type": "joy_axis", "axis": int(JOY_AXIS_LEFT_X), "value": -1.0}, tr_fn), "INPUT_PAD_LEFT_STICK_LEFT")
	assert_eq(InputNames.binding_text({"type": "joy_axis", "axis": int(JOY_AXIS_LEFT_X), "value": 1.0}, tr_fn), "INPUT_PAD_LEFT_STICK_RIGHT")
	assert_eq(InputNames.binding_text({}, tr_fn), "INPUT_UNKNOWN")
	# Every default binding has a name that is not the "unknown" fallback.
	var defaults: Dictionary = RebindModel.default_bindings()
	for raw_action: Variant in defaults.keys():
		var list: Array = defaults[raw_action]
		for entry: Variant in list:
			var binding: Dictionary = entry
			var text: String = InputNames.binding_text(binding, tr_fn)
			assert_ne(text, "INPUT_UNKNOWN", str(binding))
			assert_ne(text, "", str(binding))
