extends TestCase
# SettingsMenu in the tree: its controls write to SettingsService, follow
# changes made elsewhere, reset a tab, rebind inputs (through InputSetup's
# InputMap) and give the pause back when it closes.

var _saved: Dictionary = {}
var _saved_scale: float = 1.0
var _saved_mode: Viewport.Scaling3DMode = Viewport.SCALING_3D_MODE_BILINEAR
var _closed_count: int = 0


func before_each() -> void:
	_saved = SettingsService.settings.to_dict()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_saved_scale = tree.root.scaling_3d_scale
	_saved_mode = tree.root.scaling_3d_mode
	_closed_count = 0


func after_each() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.paused = false
	for key: String in _saved.keys():
		SettingsService.set_value(key, _saved[key])
	SettingsService.save_now()
	tree.root.scaling_3d_scale = _saved_scale
	tree.root.scaling_3d_mode = _saved_mode


func _make(pause_game: bool = false) -> SettingsMenu:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var menu: SettingsMenu = SettingsMenu.new()
	menu.pause_game = pause_game
	tree.root.add_child(menu)
	return menu


func _free(menu: SettingsMenu) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if menu.is_open():
		menu.close()
	menu.get_parent().remove_child(menu)
	menu.queue_free()
	await tree.process_frame


func _on_closed() -> void:
	_closed_count += 1


func _key_event(code: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _dodge_codes() -> Array[int]:
	var out: Array[int] = []
	for event: InputEvent in InputMap.action_get_events(InputActions.DODGE):
		if event is InputEventKey:
			out.append(int((event as InputEventKey).physical_keycode))
	return out


func test_every_setting_has_a_control() -> void:
	var menu: SettingsMenu = _make()
	for tab: StringName in SettingsMenuModel.tab_ids():
		for row: Dictionary in SettingsMenuModel.rows_for_tab(tab):
			var key: String = row["key"]
			assert_not_null(menu.control_for(key), key)
	await _free(menu)


func test_open_and_close_pause_and_restore() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var menu: SettingsMenu = _make(true)
	menu.closed.connect(_on_closed)
	await tree.process_frame
	assert_false(menu.visible)
	menu.open()
	assert_true(menu.is_open())
	assert_true(menu.visible)
	assert_true(tree.paused)
	menu.close()
	assert_false(menu.visible)
	assert_false(tree.paused)
	assert_eq(_closed_count, 1)
	# A game that was already paused stays paused.
	tree.paused = true
	menu.open()
	menu.close()
	assert_true(tree.paused)
	tree.paused = false
	await _free(menu)


func test_controls_write_settings() -> void:
	var menu: SettingsMenu = _make()
	menu.open()
	var slider: HSlider = menu.control_for("audio/music") as HSlider
	slider.value = 0.35
	assert_almost(SettingsService.get_float("audio/music"), 0.35, 0.0001)
	assert_eq(menu.value_text_of("audio/music"), "35%")
	var check: CheckButton = menu.control_for("comfort/photosensitivity_mode") as CheckButton
	check.button_pressed = true
	assert_true(SettingsService.get_bool("comfort/photosensitivity_mode"))
	assert_eq(menu.value_text_of("comfort/photosensitivity_mode"), tr("SETTING_ON"))
	var picker: OptionButton = menu.control_for("gameplay/guard_mode") as OptionButton
	picker.select(1)
	picker.item_selected.emit(1)
	assert_eq(str(SettingsService.get_value("gameplay/guard_mode")), "toggle")
	var fov: HSlider = menu.control_for("display/fov") as HSlider
	fov.value = 85.0
	assert_almost(SettingsService.get_float("display/fov"), 85.0, 0.0001)
	assert_eq(menu.value_text_of("display/fov"), "85°")
	await _free(menu)


func test_controls_follow_changes_made_elsewhere() -> void:
	var menu: SettingsMenu = _make()
	menu.open()
	SettingsService.set_value("audio/sfx", 0.2)
	var slider: HSlider = menu.control_for("audio/sfx") as HSlider
	assert_almost(slider.value, 0.2, 0.0001)
	SettingsService.set_value("comfort/flash_reduction", true)
	assert_true((menu.control_for("comfort/flash_reduction") as CheckButton).button_pressed)
	SettingsService.set_value("gameplay/boss_vitals", "hidden")
	var picker: OptionButton = menu.control_for("gameplay/boss_vitals") as OptionButton
	assert_eq(picker.selected, 2)
	# Opening again shows the current values.
	menu.close()
	SettingsService.set_value("audio/sfx", 0.9)
	menu.open()
	assert_almost((menu.control_for("audio/sfx") as HSlider).value, 0.9, 0.0001)
	await _free(menu)


func test_reset_tab_restores_defaults_on_that_tab_only() -> void:
	var menu: SettingsMenu = _make()
	menu.open()
	SettingsService.set_value("audio/music", 0.1)
	SettingsService.set_value("comfort/grain", 0.0)
	menu.show_tab(SettingsMenuModel.TAB_COMFORT)
	menu.reset_current_tab()
	assert_almost(SettingsService.get_float("comfort/grain"), 1.0, 0.0001)
	assert_almost(SettingsService.get_float("audio/music"), 0.1, 0.0001, "the audio tab was not reset")
	await _free(menu)


func test_display_scale_applies_to_the_viewport() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var menu: SettingsMenu = _make()
	menu.open()
	SettingsService.set_value("display/retro_look", true)
	(menu.control_for("display/retro_scale") as HSlider).value = 0.5
	assert_almost(tree.root.scaling_3d_scale, 0.5, 0.0001)
	assert_eq(tree.root.scaling_3d_mode, Viewport.SCALING_3D_MODE_NEAREST)
	(menu.control_for("display/retro_look") as CheckButton).button_pressed = false
	assert_almost(tree.root.scaling_3d_scale, 1.0, 0.0001, "retro look off draws at full resolution")
	await _free(menu)


func test_help_line_follows_focus() -> void:
	var menu: SettingsMenu = _make()
	menu.open()
	menu.show_tab(SettingsMenuModel.TAB_COMFORT)
	var control: Control = menu.control_for("comfort/photosensitivity_mode")
	control.focus_entered.emit()
	assert_eq(menu.help_text(), tr("SETTING_HELP_COMFORT_PHOTOSENSITIVITY_MODE"))
	assert_ne(menu.help_text(), "SETTING_HELP_COMFORT_PHOTOSENSITIVITY_MODE", "the key has an English line")
	await _free(menu)


func test_caption_preview_follows_the_caption_settings() -> void:
	var menu: SettingsMenu = _make()
	menu.open()
	var shown: Dictionary = menu.caption_preview()
	assert_true(str(shown["text"]).contains("Keeper"))
	assert_eq(int(shown["font_size"]), SettingsMenu.CAPTION_PREVIEW_BASE_SIZE)
	SettingsService.set_value("captions/size", 2.0)
	SettingsService.set_value("captions/background_opacity", 0.0)
	SettingsService.set_value("captions/speaker_names", false)
	shown = menu.caption_preview()
	assert_eq(int(shown["font_size"]), SettingsMenu.CAPTION_PREVIEW_BASE_SIZE * 2)
	assert_almost(float(shown["background_alpha"]), 0.0, 0.0001)
	assert_false(str(shown["text"]).contains("Keeper"))
	assert_false(bool(shown["dimmed"]))
	SettingsService.set_value("captions/enabled", false)
	assert_true(bool(menu.caption_preview()["dimmed"]))
	await _free(menu)


func test_rebind_through_the_menu_reaches_the_input_map() -> void:
	var menu: SettingsMenu = _make()
	menu.open()
	assert_eq(menu.binding_button_text("dodge", RebindModel.FAMILY_KBM), OS.get_keycode_string(KEY_SPACE))
	assert_true(menu.bind_input("dodge", {"type": "key", "code": int(KEY_X)}))
	assert_eq(_dodge_codes(), [int(KEY_X)] as Array[int])
	assert_eq(menu.binding_button_text("dodge", RebindModel.FAMILY_KBM), OS.get_keycode_string(KEY_X))
	assert_true(SettingsService.get_value("controls/remaps") is Dictionary)
	var remaps: Dictionary = SettingsService.get_value("controls/remaps")
	assert_has(remaps, "dodge")
	assert_gt(float(menu.status_text().length()), 0.0)
	# The saved form survives a trip through JSON, where numbers become floats.
	var stored: Dictionary = JSON.parse_string(JSON.stringify(remaps))
	var back: Dictionary = RebindModel.effective_bindings(stored)
	assert_eq(InputActions.event_from_dict((back["dodge"] as Array)[0]) is InputEventKey, true)
	menu.reset_action_bindings("dodge")
	assert_eq(_dodge_codes(), [int(KEY_SPACE)] as Array[int])
	await _free(menu)


func test_rebind_to_a_used_key_swaps_in_the_input_map() -> void:
	var menu: SettingsMenu = _make()
	menu.open()
	assert_true(menu.bind_input("dodge", {"type": "key", "code": int(KEY_Q)}))
	assert_eq(_dodge_codes(), [int(KEY_Q)] as Array[int])
	var special_codes: Array[int] = []
	for event: InputEvent in InputMap.action_get_events(InputActions.SPECIAL):
		if event is InputEventKey:
			special_codes.append(int((event as InputEventKey).physical_keycode))
	assert_eq(special_codes, [int(KEY_SPACE)] as Array[int])
	menu.show_tab(SettingsMenuModel.TAB_CONTROLS)
	menu.reset_current_tab()
	assert_eq(_dodge_codes(), [int(KEY_SPACE)] as Array[int])
	assert_true((SettingsService.get_value("controls/remaps") as Dictionary).is_empty())
	await _free(menu)


func test_refused_rebind_changes_nothing() -> void:
	var menu: SettingsMenu = _make()
	menu.open()
	assert_false(menu.bind_input("camera_up", {"type": "key", "code": int(KEY_F1)}))
	assert_true((SettingsService.get_value("controls/remaps") as Dictionary).is_empty())
	assert_gt(float(menu.status_text().length()), 0.0)
	await _free(menu)


func test_listening_binds_the_next_input() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var menu: SettingsMenu = _make()
	menu.open()
	menu.binding_button("dodge", RebindModel.FAMILY_KBM).pressed.emit()
	assert_true(menu.is_listening())
	assert_eq(menu.binding_button_text("dodge", RebindModel.FAMILY_KBM), tr("CONTROLS_PRESS_INPUT"))
	await tree.process_frame
	# An input of the other family is ignored.
	var pad: InputEventJoypadButton = InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_Y
	pad.pressed = true
	tree.root.push_input(pad)
	assert_true(menu.is_listening())
	tree.root.push_input(_key_event(KEY_X))
	assert_false(menu.is_listening())
	assert_eq(_dodge_codes(), [int(KEY_X)] as Array[int])
	# The gamepad column listens for gamepad inputs.
	menu.binding_button("dodge", RebindModel.FAMILY_PAD).pressed.emit()
	await tree.process_frame
	tree.root.push_input(pad)
	assert_false(menu.is_listening())
	var pad_buttons: Array[int] = []
	for event: InputEvent in InputMap.action_get_events(InputActions.DODGE):
		if event is InputEventJoypadButton:
			pad_buttons.append(int((event as InputEventJoypadButton).button_index))
	assert_eq(pad_buttons, [int(JOY_BUTTON_Y)] as Array[int])
	await _free(menu)


func test_escape_cancels_listening_and_the_listening_press_is_not_bound() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var menu: SettingsMenu = _make()
	menu.open()
	menu.start_listening("dodge", RebindModel.FAMILY_KBM)
	# Same frame as the start: ignored.
	tree.root.push_input(_key_event(KEY_X))
	assert_true(menu.is_listening())
	await tree.process_frame
	tree.root.push_input(_key_event(KEY_ESCAPE))
	assert_false(menu.is_listening())
	assert_true(menu.is_open(), "Escape only cancelled the listening")
	assert_eq(_dodge_codes(), [int(KEY_SPACE)] as Array[int])
	assert_eq(menu.binding_button_text("dodge", RebindModel.FAMILY_KBM), OS.get_keycode_string(KEY_SPACE))
	await _free(menu)


func test_listening_times_out() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var menu: SettingsMenu = _make()
	menu.open()
	menu.start_listening("jump", RebindModel.FAMILY_KBM)
	await tree.process_frame
	menu._process(SettingsMenu.LISTEN_SECONDS + 0.1)
	assert_false(menu.is_listening())
	assert_eq(menu.binding_button_text("jump", RebindModel.FAMILY_KBM), OS.get_keycode_string(KEY_CTRL))
	await _free(menu)


func test_pause_action_closes_the_menu() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var menu: SettingsMenu = _make()
	menu.open()
	tree.root.push_input(_key_event(KEY_ESCAPE))
	assert_false(menu.is_open())
	await _free(menu)


func test_shoulder_buttons_switch_tabs() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var menu: SettingsMenu = _make()
	menu.open()
	assert_eq(menu.current_tab(), SettingsMenuModel.TAB_AUDIO)
	var next: InputEventJoypadButton = InputEventJoypadButton.new()
	next.button_index = JOY_BUTTON_RIGHT_SHOULDER
	next.pressed = true
	tree.root.push_input(next)
	assert_eq(menu.current_tab(), SettingsMenuModel.TAB_DISPLAY)
	var previous: InputEventJoypadButton = InputEventJoypadButton.new()
	previous.button_index = JOY_BUTTON_LEFT_SHOULDER
	previous.pressed = true
	tree.root.push_input(previous)
	tree.root.push_input(previous)
	assert_eq(menu.current_tab(), SettingsMenuModel.TAB_CONTROLS, "the tabs wrap round")
	await _free(menu)


func test_help_line_clears_when_the_tab_changes() -> void:
	var menu: SettingsMenu = _make()
	menu.open()
	menu.show_tab(SettingsMenuModel.TAB_COMFORT)
	menu.control_for("comfort/photosensitivity_mode").focus_entered.emit()
	assert_ne(menu.help_text(), "")
	menu.show_tab(SettingsMenuModel.TAB_CONTROLS)
	assert_eq(menu.help_text(), "")
	await _free(menu)


func test_listening_prompt_survives_a_refresh() -> void:
	var menu: SettingsMenu = _make()
	menu.open()
	menu.start_listening("jump", RebindModel.FAMILY_PAD)
	menu.bind_input("dodge", {"type": "key", "code": int(KEY_X)})
	assert_true(menu.is_listening())
	assert_eq(menu.binding_button_text("jump", RebindModel.FAMILY_PAD), tr("CONTROLS_PRESS_INPUT"))
	await _free(menu)
