class_name SettingsMenu
extends CanvasLayer
# The settings menu (build plan S4.10, technical design §14): tabs for audio,
# display, comfort, gameplay, captions and controls, built from
# SettingsMenuModel on SettingsService. Every change applies at once and is
# saved by the service half a second later; closing saves now.
# Thin wrapper: what is listed lives in SettingsMenuModel, what a rebind does
# in RebindModel, and the values in SettingsService.
# Call open() and close(); while open the menu pauses the tree (pause_game).
# Closing: the pause action, Escape or ui_cancel. Gamepad: the shoulders switch
# tabs, the d-pad moves between rows.

signal closed

const MENU_LAYER: int = 50
const PANEL_SIZE := Vector2(940.0, 600.0)
const LABEL_WIDTH: float = 320.0
const CONTROL_WIDTH: float = 280.0
const VALUE_WIDTH: float = 110.0
const BINDING_WIDTH: float = 220.0
# Listening for an input gives up after this many seconds.
const LISTEN_SECONDS: float = 6.0
const CAPTION_PREVIEW_BASE_SIZE: int = 20

@export var pause_game: bool = true

var _panel: PanelContainer = null
var _tabs: TabContainer = null
var _help: Label = null
var _status: Label = null
var _open: bool = false
var _was_paused: bool = false
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
# key -> {"row": Dictionary, "control": Control, "value": Label}
var _rows: Dictionary = {}
# "action:family" -> Button; action -> Button for the per-action reset.
var _binding_buttons: Dictionary = {}
var _caption_preview: PanelContainer = null
var _caption_preview_label: Label = null
var _updating: bool = false
var _listen_action: String = ""
var _listen_family: StringName = &""
var _listen_left: float = 0.0
var _listen_frame: int = -1


func _ready() -> void:
	layer = MENU_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	set_process(false)
	SettingsService.changed.connect(_on_setting_changed)


func _exit_tree() -> void:
	if SettingsService.changed.is_connected(_on_setting_changed):
		SettingsService.changed.disconnect(_on_setting_changed)
	if _open:
		Input.mouse_mode = _previous_mouse_mode
		if pause_game and is_inside_tree():
			get_tree().paused = _was_paused


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	_refresh_all()
	visible = true
	set_process(true)
	# The menu needs the pointer, whatever the game had done with it.
	_previous_mouse_mode = Input.mouse_mode
	if _previous_mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pause_game:
		_was_paused = get_tree().paused
		get_tree().paused = true
	_focus_first_row()


func close() -> void:
	if not _open:
		return
	_cancel_listening()
	_open = false
	visible = false
	set_process(false)
	SettingsService.save_now()
	Input.mouse_mode = _previous_mouse_mode
	if pause_game:
		get_tree().paused = _was_paused
	closed.emit()


func toggle() -> void:
	if _open:
		close()
	else:
		open()


# Shows a tab by its id (for tests and the capture).
func show_tab(tab: StringName) -> void:
	var index: int = SettingsMenuModel.tab_ids().find(tab)
	if index >= 0:
		_tabs.current_tab = index


func current_tab() -> StringName:
	return SettingsMenuModel.tab_ids()[_tabs.current_tab]


# The control that edits a setting, for tests (an HSlider, CheckButton or OptionButton).
func control_for(key: String) -> Control:
	if _rows.has(key):
		var entry: Dictionary = _rows[key]
		return entry["control"]
	return null


# The text shown next to a setting's control.
func value_text_of(key: String) -> String:
	if _rows.has(key):
		var entry: Dictionary = _rows[key]
		var label: Label = entry["value"]
		return label.text
	return ""


# The text on a binding button, for tests.
func binding_button_text(action: String, family: StringName) -> String:
	var button: Button = _binding_buttons.get(_button_id(action, family), null)
	if button == null:
		return ""
	return button.text


func binding_button(action: String, family: StringName) -> Button:
	return _binding_buttons.get(_button_id(action, family), null)


# What the caption preview shows, for tests and capture logs.
func caption_preview() -> Dictionary:
	if _caption_preview == null:
		return {}
	var style: StyleBoxFlat = _caption_preview.get_theme_stylebox("panel") as StyleBoxFlat
	return {
		"text": _caption_preview_label.text,
		"font_size": _caption_preview_label.label_settings.font_size,
		"background_alpha": style.bg_color.a,
		"dimmed": _caption_preview.modulate.a < 1.0,
	}


func status_text() -> String:
	return _status.text


func help_text() -> String:
	return _help.text


func is_listening() -> bool:
	return _listen_action != ""


# Starts waiting for the next input to bind to an action (what clicking a
# binding button does).
func start_listening(action: String, family: StringName) -> void:
	_cancel_listening()
	_listen_action = action
	_listen_family = family
	_listen_left = LISTEN_SECONDS
	_listen_frame = Engine.get_process_frames()
	var button: Button = binding_button(action, family)
	if button != null:
		button.text = tr("CONTROLS_PRESS_INPUT")
	_set_status("")


# Resets everything on the current tab to the defaults.
func reset_current_tab() -> void:
	var tab: StringName = current_tab()
	for row: Dictionary in SettingsMenuModel.rows_for_tab(tab):
		SettingsService.set_value(str(row["key"]), row["default"])
	if tab == SettingsMenuModel.TAB_CONTROLS:
		SettingsService.set_value("controls/remaps", {})
		_set_status(tr("CONTROLS_RESET_DONE"))
		_refresh_bindings()


func _process(delta: float) -> void:
	if _listen_action == "":
		return
	_listen_left -= delta
	if _listen_left <= 0.0:
		_cancel_listening()
		_refresh_bindings()


func _input(event: InputEvent) -> void:
	if not _open or _listen_action == "":
		return
	# The press that started the listening is not the input to bind.
	if Engine.get_process_frames() == _listen_frame:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		_cancel_listening()
		_refresh_bindings()
		get_viewport().set_input_as_handled()
		return
	var binding: Dictionary = RebindModel.binding_from_event(event)
	if binding.is_empty() or RebindModel.family_of(binding) != _listen_family:
		return
	get_viewport().set_input_as_handled()
	bind_input(_listen_action, binding)
	_cancel_listening()


func _unhandled_input(event: InputEvent) -> void:
	if not _open or _listen_action != "":
		return
	if event.is_action_pressed(InputActions.PAUSE) or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
		return
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var pad: InputEventJoypadButton = event
		if pad.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_step_tab(-1)
			get_viewport().set_input_as_handled()
		elif pad.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			_step_tab(1)
			get_viewport().set_input_as_handled()


# Binds an input to an action as the menu does after listening; returns whether
# it was done. The result is stored in controls/remaps, which InputSetup applies.
func bind_input(action: String, binding: Dictionary) -> bool:
	var current: Dictionary = _current_bindings()
	var result: Dictionary = RebindModel.assign(current, action, binding)
	if not bool(result["ok"]):
		var other: String = RebindModel.owner_of(current, binding, action)
		_set_status(tr("CONTROLS_REFUSED") % [InputNames.binding_text(binding, Callable(self, "tr")), tr(InputNames.action_key(other))])
		_refresh_bindings()
		return false
	var new_bindings: Dictionary = result["bindings"]
	SettingsService.set_value("controls/remaps", RebindModel.to_remaps(new_bindings))
	var input_name: String = InputNames.binding_text(binding, Callable(self, "tr"))
	var taken_from: String = str(result["taken_from"])
	if taken_from == "":
		_set_status(tr("CONTROLS_BOUND") % [tr(InputNames.action_key(action)), input_name])
	elif bool(result["swapped"]):
		_set_status(tr("CONTROLS_SWAPPED") % [tr(InputNames.action_key(action)), tr(InputNames.action_key(taken_from))])
	else:
		_set_status(tr("CONTROLS_TAKEN") % [input_name, tr(InputNames.action_key(taken_from))])
	_refresh_bindings()
	return true


func reset_action_bindings(action: String) -> void:
	var fresh: Dictionary = RebindModel.reset_action(_current_bindings(), action)
	SettingsService.set_value("controls/remaps", RebindModel.to_remaps(fresh))
	_set_status(tr("CONTROLS_ACTION_RESET") % tr(InputNames.action_key(action)))
	_refresh_bindings()


# --- Building ---------------------------------------------------------------

func _build() -> void:
	var root: Control = Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre: CenterContainer = CenterContainer.new()
	centre.name = "Centre"
	root.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.custom_minimum_size = PANEL_SIZE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.08, 0.97)
	style.border_color = Color(0.45, 0.12, 0.14)
	style.set_border_width_all(2)
	style.set_content_margin_all(16.0)
	_panel.add_theme_stylebox_override("panel", style)
	centre.add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	var title: Label = Label.new()
	title.name = "Title"
	title.text = tr("SETTINGS_TITLE")
	title.add_theme_font_size_override("font_size", 26)
	column.add_child(title)
	_tabs = TabContainer.new()
	_tabs.name = "Tabs"
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_tabs)
	for tab: StringName in SettingsMenuModel.tab_ids():
		_build_tab(tab)
	# The help line belongs to the row that had focus, so it goes with the tab.
	_tabs.tab_changed.connect(_on_tab_changed)
	_help = Label.new()
	_help.name = "Help"
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.custom_minimum_size = Vector2(0.0, 44.0)
	_help.modulate = Color(0.8, 0.85, 0.95)
	column.add_child(_help)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	var reset: Button = Button.new()
	reset.name = "ResetTab"
	reset.text = tr("SETTINGS_RESET_TAB")
	reset.pressed.connect(reset_current_tab)
	buttons.add_child(reset)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	var close_button: Button = Button.new()
	close_button.name = "Close"
	close_button.text = tr("SETTINGS_CLOSE")
	close_button.pressed.connect(close)
	buttons.add_child(close_button)


func _build_tab(tab: StringName) -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = String(tab).capitalize()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	_tabs.add_child(scroll)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, tr(SettingsMenuModel.tab_title_key(tab)))
	for row: Dictionary in SettingsMenuModel.rows_for_tab(tab):
		list.add_child(_build_row(row))
	if tab == SettingsMenuModel.TAB_CAPTIONS:
		_build_caption_preview(list)
	if tab == SettingsMenuModel.TAB_CONTROLS:
		_build_bindings(list)


func _build_row(row: Dictionary) -> Control:
	var key: String = str(row["key"])
	var line: HBoxContainer = HBoxContainer.new()
	line.name = key.replace("/", "_")
	line.add_theme_constant_override("separation", 12)
	var label: Label = Label.new()
	label.text = tr(str(row["label"]))
	label.custom_minimum_size = Vector2(LABEL_WIDTH, 0.0)
	line.add_child(label)
	var value_label: Label = Label.new()
	value_label.custom_minimum_size = Vector2(VALUE_WIDTH, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var control: Control = null
	var kind: int = row["kind"]
	match kind:
		SettingsMenuModel.Kind.SLIDER:
			var slider: HSlider = HSlider.new()
			slider.min_value = float(row["min"])
			slider.max_value = float(row["max"])
			slider.step = float(row["step"])
			slider.custom_minimum_size = Vector2(CONTROL_WIDTH, 24.0)
			slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slider.value_changed.connect(_on_slider_changed.bind(key))
			control = slider
		SettingsMenuModel.Kind.TOGGLE:
			var check: CheckButton = CheckButton.new()
			check.custom_minimum_size = Vector2(CONTROL_WIDTH, 0.0)
			check.toggled.connect(_on_toggled.bind(key))
			control = check
		_:
			var picker: OptionButton = OptionButton.new()
			picker.custom_minimum_size = Vector2(CONTROL_WIDTH, 0.0)
			var options: Array = row["options"]
			for value: Variant in options:
				picker.add_item(tr(SettingsMenuModel.option_key(str(value))))
			picker.item_selected.connect(_on_option_selected.bind(key))
			control = picker
	control.name = "Control"
	line.add_child(control)
	line.add_child(value_label)
	var help_key: String = str(row["help"])
	var help_line: String = tr(help_key) if help_key != "" else ""
	control.focus_entered.connect(_show_help.bind(help_line))
	control.mouse_entered.connect(_show_help.bind(help_line))
	_rows[key] = {"row": row, "control": control, "value": value_label}
	return line


func _build_caption_preview(list: VBoxContainer) -> void:
	var title: Label = Label.new()
	title.text = tr("SETTINGS_PREVIEW")
	list.add_child(title)
	_caption_preview = PanelContainer.new()
	_caption_preview.name = "CaptionPreview"
	_caption_preview.custom_minimum_size = Vector2(0.0, 70.0)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.set_content_margin_all(8.0)
	_caption_preview.add_theme_stylebox_override("panel", style)
	_caption_preview_label = Label.new()
	_caption_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var settings: LabelSettings = LabelSettings.new()
	settings.outline_size = 3
	settings.outline_color = Color(0.0, 0.0, 0.0, 0.9)
	_caption_preview_label.label_settings = settings
	_caption_preview.add_child(_caption_preview_label)
	list.add_child(_caption_preview)


func _build_bindings(list: VBoxContainer) -> void:
	var rule: HSeparator = HSeparator.new()
	list.add_child(rule)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	list.add_child(head)
	head.add_child(_header_label("CONTROLS_ACTION", LABEL_WIDTH - 80.0))
	head.add_child(_header_label("CONTROLS_KEYBOARD", BINDING_WIDTH))
	head.add_child(_header_label("CONTROLS_GAMEPAD", BINDING_WIDTH))
	_status = Label.new()
	_status.name = "Status"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.modulate = Color(1.0, 0.85, 0.5)
	for action: StringName in RebindModel.remappable_actions():
		var action_name: String = String(action)
		var line: HBoxContainer = HBoxContainer.new()
		line.name = "Action_" + action_name
		line.add_theme_constant_override("separation", 12)
		var label: Label = Label.new()
		label.text = tr(InputNames.action_key(action_name))
		label.custom_minimum_size = Vector2(LABEL_WIDTH - 80.0, 0.0)
		line.add_child(label)
		for family: StringName in [RebindModel.FAMILY_KBM, RebindModel.FAMILY_PAD]:
			var button: Button = Button.new()
			button.custom_minimum_size = Vector2(BINDING_WIDTH, 0.0)
			button.clip_text = true
			button.pressed.connect(start_listening.bind(action_name, family))
			button.focus_entered.connect(_show_help.bind(tr("CONTROLS_HELP")))
			line.add_child(button)
			_binding_buttons[_button_id(action_name, family)] = button
		var reset: Button = Button.new()
		reset.text = tr("CONTROLS_RESET_ACTION")
		reset.pressed.connect(reset_action_bindings.bind(action_name))
		line.add_child(reset)
		list.add_child(line)
	list.add_child(_status)


func _header_label(text_key: String, width: float) -> Label:
	var label: Label = Label.new()
	label.text = tr(text_key)
	label.custom_minimum_size = Vector2(width, 0.0)
	label.modulate = Color(0.75, 0.75, 0.8)
	return label


# --- Showing values ---------------------------------------------------------

func _refresh_all() -> void:
	for key: String in _rows.keys():
		_refresh_row(key)
	_refresh_bindings()
	_refresh_caption_preview()
	_show_help("")


func _refresh_row(key: String) -> void:
	var entry: Dictionary = _rows[key]
	var row: Dictionary = entry["row"]
	var control: Control = entry["control"]
	var value: Variant = SettingsService.get_value(key)
	_updating = true
	var kind: int = row["kind"]
	match kind:
		SettingsMenuModel.Kind.SLIDER:
			(control as HSlider).value = float(value)
		SettingsMenuModel.Kind.TOGGLE:
			(control as CheckButton).button_pressed = bool(value)
		_:
			var options: Array = row["options"]
			(control as OptionButton).select(options.find(str(value)))
	_updating = false
	var value_label: Label = entry["value"]
	value_label.text = SettingsMenuModel.value_text(row, value, Callable(self, "tr"))


func _refresh_bindings() -> void:
	if _binding_buttons.is_empty():
		return
	var bindings: Dictionary = _current_bindings()
	for action: StringName in RebindModel.remappable_actions():
		for family: StringName in [RebindModel.FAMILY_KBM, RebindModel.FAMILY_PAD]:
			var button: Button = _binding_buttons[_button_id(String(action), family)]
			var names: PackedStringArray = PackedStringArray()
			for binding: Variant in RebindModel.bindings_in_family(bindings, String(action), family):
				names.append(InputNames.binding_text(binding, Callable(self, "tr")))
			if _listen_action == String(action) and _listen_family == family:
				button.text = tr("CONTROLS_PRESS_INPUT")
			else:
				button.text = " / ".join(names) if not names.is_empty() else tr("INPUT_UNBOUND")


func _refresh_caption_preview() -> void:
	if _caption_preview == null:
		return
	var speech: String = tr("CAPTION_SAMPLE_SPEECH")
	var text: String = speech
	if SettingsService.get_bool("captions/speaker_names"):
		text = tr("CAPTION_SPEECH_NAMED") % [tr("CAPTION_SAMPLE_SPEAKER"), speech]
	_caption_preview_label.text = text
	_caption_preview_label.label_settings.font_size = roundi(float(CAPTION_PREVIEW_BASE_SIZE) * SettingsService.get_float("captions/size"))
	var style: StyleBoxFlat = _caption_preview.get_theme_stylebox("panel") as StyleBoxFlat
	style.bg_color = Color(0.0, 0.0, 0.0, SettingsService.get_float("captions/background_opacity"))
	# Captions off: show the preview dimmed, so the player sees why nothing shows in play.
	_caption_preview.modulate = Color(1.0, 1.0, 1.0, 1.0 if SettingsService.get_bool("captions/enabled") else 0.35)


func _show_help(text: String) -> void:
	if _help != null:
		_help.text = text


func _set_status(text: String) -> void:
	if _status != null:
		_status.text = text


func _focus_first_row() -> void:
	var control: Control = control_for(str(SettingsMenuModel.rows_for_tab(current_tab())[0]["key"]))
	if control != null and control.is_visible_in_tree():
		control.grab_focus()


func _step_tab(step: int) -> void:
	var count: int = _tabs.get_tab_count()
	_tabs.current_tab = posmod(_tabs.current_tab + step, count)


func _cancel_listening() -> void:
	_listen_action = ""
	_listen_family = &""
	_listen_frame = -1


func _current_bindings() -> Dictionary:
	var remaps: Variant = SettingsService.get_value("controls/remaps")
	return RebindModel.effective_bindings(remaps if remaps is Dictionary else {})


static func _button_id(action: String, family: StringName) -> String:
	return "%s:%s" % [action, String(family)]


# --- Reactions --------------------------------------------------------------

func _on_tab_changed(_index: int) -> void:
	_show_help("")


func _on_slider_changed(value: float, key: String) -> void:
	if not _updating:
		SettingsService.set_value(key, value)


func _on_toggled(pressed: bool, key: String) -> void:
	if not _updating:
		SettingsService.set_value(key, pressed)


func _on_option_selected(index: int, key: String) -> void:
	if _updating:
		return
	var entry: Dictionary = _rows[key]
	var row: Dictionary = entry["row"]
	var options: Array = row["options"]
	SettingsService.set_value(key, options[index])


func _on_setting_changed(key: String, _value: Variant) -> void:
	if _rows.has(key):
		_refresh_row(key)
	if key == "controls/remaps":
		_refresh_bindings()
	if key.begins_with("captions/"):
		_refresh_caption_preview()
	if key == "display/retro_look" or key == "display/retro_scale":
		RenderSettings.apply_to(get_viewport())
