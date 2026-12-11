class_name CaptionView
extends CanvasLayer
# Draws the caption queue (build plan S4.9): up to CaptionQueue.MAX_LINES lines,
# centred along the bottom edge, above the combat HUD (layer 20). Thin wrapper:
# the rules live in CaptionQueue, which reads SettingsService.settings, so
# changes in the captions menu apply on the next frame.
# Other systems call post_speech(), post_sound() or post_sound_at(); nothing
# calls them yet (the audio director and the story steps will).

const BASE_FONT_SIZE: int = 20
# Narrow enough to clear the player panel at the bottom-left (16 + 280 px) at 1280 wide.
const LINE_WIDTH: float = 640.0
const BOTTOM_MARGIN: float = 24.0
const TEXT_COLOR: Color = Color(1.0, 1.0, 1.0)
const SOUND_COLOR: Color = Color(0.82, 0.9, 1.0)

var queue: CaptionQueue = null

var _box: VBoxContainer = null
# One slot per possible line: {"panel": PanelContainer, "label": Label}.
var _slots: Array[Dictionary] = []


func _ready() -> void:
	layer = 25
	# Captions must keep running while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	if queue == null:
		queue = CaptionQueue.new(SettingsService.settings)
	_build()
	_refresh()


func post_speech(text_key: String, speaker_key: String = "", seconds: float = 0.0) -> bool:
	return queue.post_speech(text_key, speaker_key, seconds)


func post_sound(text_key: String, direction: StringName = &"", seconds: float = 0.0, source_key: String = "") -> bool:
	return queue.post_sound(text_key, direction, seconds, source_key)


# A sound at a place in the world: the direction is worked out from the
# current 3D camera, which is also where the player hears from.
func post_sound_at(text_key: String, world_position: Vector3, source_key: String = "", seconds: float = 0.0) -> bool:
	var direction: StringName = &""
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		direction = CaptionQueue.direction_of(camera.global_position, -camera.global_basis.z, world_position)
	return queue.post_sound(text_key, direction, seconds, source_key)


func _process(delta: float) -> void:
	queue.tick(delta)
	_refresh()


# What is on screen, for tests and capture logs: one Dictionary per shown line,
# {"text": String, "sound": bool, "font_size": int, "background_alpha": float}.
func snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot: Dictionary in _slots:
		var panel: PanelContainer = slot["panel"]
		if not panel.visible:
			continue
		var label: Label = slot["label"]
		var style: StyleBoxFlat = panel.get_theme_stylebox("panel") as StyleBoxFlat
		out.append({
			"text": label.text,
			"sound": bool(label.get_meta("sound", false)),
			"font_size": label.label_settings.font_size,
			"background_alpha": style.bg_color.a,
		})
	return out


func _build() -> void:
	_box = VBoxContainer.new()
	_box.name = "Lines"
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 4)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for i: int in CaptionQueue.MAX_LINES:
		var panel: PanelContainer = PanelContainer.new()
		panel.name = "Line%d" % i
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.visible = false
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.set_content_margin_all(6.0)
		style.set_corner_radius_all(3)
		panel.add_theme_stylebox_override("panel", style)
		var label: Label = Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# A wrapping label needs a width of its own inside a container, or it
		# wraps at every word.
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(LINE_WIDTH, 0.0)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var settings: LabelSettings = LabelSettings.new()
		settings.font_size = BASE_FONT_SIZE
		settings.outline_size = 3
		settings.outline_color = Color(0.0, 0.0, 0.0, 0.9)
		label.label_settings = settings
		panel.add_child(label)
		_box.add_child(panel)
		_slots.append({"panel": panel, "label": label})
	add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, int(BOTTOM_MARGIN))


func _refresh() -> void:
	var lines: Array[CaptionLine] = queue.visible_lines()
	var font_size: int = roundi(float(BASE_FONT_SIZE) * queue.font_scale())
	var alpha: float = queue.background_alpha()
	for i: int in _slots.size():
		var slot: Dictionary = _slots[i]
		var panel: PanelContainer = slot["panel"]
		if i >= lines.size():
			panel.visible = false
			continue
		var line: CaptionLine = lines[i]
		var label: Label = slot["label"]
		var style: StyleBoxFlat = panel.get_theme_stylebox("panel") as StyleBoxFlat
		style.bg_color = Color(0.0, 0.0, 0.0, alpha)
		label.text = queue.line_text(line)
		label.label_settings.font_size = font_size
		label.label_settings.font_color = TEXT_COLOR if line.is_speech() else SOUND_COLOR
		label.set_meta("sound", not line.is_speech())
		panel.visible = true
