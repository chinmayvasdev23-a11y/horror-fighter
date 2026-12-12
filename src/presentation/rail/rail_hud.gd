class_name RailHud
extends CanvasLayer
# What a first-person path scene draws over the view (S5.7): the gaze reticle
# with its dwell ring and the name of what is looked at, a note about something
# examined, the sequence's line with its "read on" wedge, the input hint, and a
# choice (prompt, timer, and the answers' names over the things to look at; an
# answer with nothing to look at is boxed). RailView feeds it; it decides
# nothing. There is nothing to click: the mouse stays captured. Sizes are for the 720p
# canvas. Layer 22, like the comic pages: above the HUD (20), below the
# captions (25) and the menus (50).

const LAYER_INDEX: int = 22
# At caption size 100 %; all of them grow with `captions/size`, and the line is
# never smaller than the captions themselves.
const LINE_FONT: int = 24
const SMALL_FONT: int = 20
const LINE_WIDTH: float = 760.0
const TEXT_COLOR: Color = Color(0.94, 0.92, 0.87)
const SPEAKER_COLOR: Color = Color(0.86, 0.72, 0.5)
const DOT_RADIUS: float = 2.5
const RING_RADIUS: float = 15.0
# Markers stay this far inside the screen, so one behind the player's look
# limit still shows which side it is on.
const MARKER_MARGIN: float = 24.0
const MARKER_GAP: float = 16.0

var _root: Control = null
var _reticle: Control = null
var _name: Label = null
var _note: Label = null
var _line_box: PanelContainer = null
var _speaker: Label = null
var _line: Label = null
var _hint: Label = null
var _prompt: Label = null
var _bar: ProgressBar = null
var _top: VBoxContainer = null
# option index -> Label over the thing to look at.
var _markers: Dictionary = {}
# option index -> where the circle of a boxed answer is.
var _spot_points: Dictionary = {}

var _fraction: float = 0.0
var _on_target: bool = false
var _note_left: float = 0.0
var _line_key: String = ""
var _speaker_key: String = ""


func _init() -> void:
	layer = LAYER_INDEX
	_root = Control.new()
	_root.name = "Rail"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_reticle = Control.new()
	_reticle.name = "Reticle"
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.draw.connect(_on_reticle_draw)
	_root.add_child(_reticle)
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_name = _label("Name", SPEAKER_COLOR)
	_root.add_child(_name)
	_note = _label("Note", TEXT_COLOR)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_root.add_child(_note)

	_line_box = PanelContainer.new()
	_line_box.name = "Line"
	_line_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line_box.visible = false
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.set_content_margin_all(10.0)
	style.set_corner_radius_all(3)
	_line_box.add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker = _label("Speaker", SPEAKER_COLOR)
	column.add_child(_speaker)
	_line = _label("Text", TEXT_COLOR)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size = Vector2(LINE_WIDTH, 0.0)
	column.add_child(_line)
	_line_box.add_child(column)
	_root.add_child(_line_box)

	_hint = _label("Hint", TEXT_COLOR)
	_root.add_child(_hint)

	_top = VBoxContainer.new()
	_top.name = "Prompt"
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.visible = false
	_prompt = _label("Question", TEXT_COLOR)
	_top.add_child(_prompt)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.custom_minimum_size = Vector2(LINE_WIDTH * 0.5, 6.0)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_top.add_child(_bar)
	_root.add_child(_top)

	_root.resized.connect(_layout)


func open() -> void:
	_root.visible = true
	_layout()


func close() -> void:
	hide_line()
	hide_hint()
	hide_choice()
	_note.text = ""
	_note_left = 0.0
	set_reticle(0.0, false, "")
	_root.visible = false


func is_open() -> bool:
	return _root.visible


# `fraction` of the dwell done; `on_target` swells the dot; `name_key` may be
# empty.
func set_reticle(fraction: float, on_target: bool, name_key: String) -> void:
	_fraction = fraction
	_on_target = on_target
	var text: String = tr(name_key) if name_key != "" and on_target else ""
	if _name.text != text:
		_name.text = text
		_layout()
	_reticle.queue_redraw()


func ring_fraction() -> float:
	return _fraction


func name_text() -> String:
	return _name.text


func show_line(speaker_key: String, text_key: String) -> void:
	_speaker_key = speaker_key
	_line_key = text_key
	_line_box.visible = true
	_layout()


func hide_line() -> void:
	_line_key = ""
	_speaker_key = ""
	_line_box.visible = false


func line_text() -> String:
	return _line.text if _line_box.visible else ""


func speaker_text() -> String:
	return _speaker.text if _line_box.visible and _speaker.visible else ""


func line_font_size() -> int:
	return _line.get_theme_font_size("font_size")


# A passing remark about something looked at.
func show_note(text_key: String, seconds: float) -> void:
	_note.text = tr(text_key)
	_note_left = seconds
	_layout()


func note_text() -> String:
	return _note.text


func advance(delta: float) -> void:
	if _note_left > 0.0:
		_note_left -= delta
		if _note_left <= 0.0:
			_note.text = ""


func show_hint(text: String) -> void:
	_hint.text = text
	_layout()


func hide_hint() -> void:
	_hint.text = ""


func hint_text() -> String:
	return _hint.text


func show_choice(prompt_key: String, timed: bool) -> void:
	hide_choice()
	_prompt.text = tr(prompt_key) if prompt_key != "" else ""
	_prompt.visible = prompt_key != ""
	_bar.visible = timed
	_bar.value = 1.0
	_top.visible = true
	_layout()


func set_time_left(fraction: float) -> void:
	_bar.value = fraction


# The name of an answer, over the thing that gives it (`at` in canvas pixels;
# `behind` when it is behind the camera). `boxed` is for an answer with nothing
# in the scene: its name is framed above `at`, and a circle drawn there is the
# thing to look at.
func set_marker(index: int, text_key: String, at: Vector2, behind: bool, boxed: bool = false) -> void:
	var tag: Label = _markers.get(index) as Label
	if tag == null:
		tag = _label("Marker%d" % index, TEXT_COLOR)
		tag.text = tr(text_key)
		if boxed:
			tag.add_theme_stylebox_override("normal", _box_style())
		_markers[index] = tag
		_root.add_child(tag)
		_apply_font(tag, SMALL_FONT)
		_root.move_child(_reticle, -1)
	tag.reset_size()
	var box: Vector2 = tag.get_minimum_size()
	var room: Vector2 = _root.size - box - Vector2.ONE * MARKER_MARGIN
	var point: Vector2 = at - box * 0.5
	if boxed:
		point.y = at.y - box.y - RING_RADIUS - 4.0
		_spot_points[index] = at
	if behind:
		point.x = MARKER_MARGIN if at.x > _root.size.x * 0.5 else room.x
		point.y = _root.size.y * 0.5
	tag.position = point.clamp(Vector2.ONE * MARKER_MARGIN, room.max(Vector2.ONE * MARKER_MARGIN))


# Names of things close together (or in large text) are moved apart, left and
# right, keeping their order; with no room beside, one goes above. Each name is
# checked against all those left of it, as one at another height can sit
# between two that collide. Call after the frame's set_marker() calls.
func settle_markers() -> void:
	var tags: Array = _markers.values()
	tags.sort_custom(_left_of)
	var edge: float = _root.size.x - MARKER_MARGIN
	for i: int in range(1, tags.size()):
		var tag: Label = tags[i]
		for j: int in i:
			var before: Label = tags[j]
			var taken: Rect2 = Rect2(before.position, before.size).grow(MARKER_GAP * 0.5)
			if not taken.intersects(Rect2(tag.position, tag.size)):
				continue
			var overlap: float = before.position.x + before.size.x + MARKER_GAP - tag.position.x
			before.position.x = maxf(before.position.x - overlap * 0.5, MARKER_MARGIN)
			tag.position.x = before.position.x + before.size.x + MARKER_GAP
			if tag.position.x + tag.size.x > edge:
				tag.position = Vector2(maxf(edge - tag.size.x, MARKER_MARGIN), before.position.y - tag.size.y - MARKER_GAP)
	_reticle.queue_redraw()


func marker(index: int) -> Label:
	return _markers.get(index) as Label


func hide_choice() -> void:
	_top.visible = false
	_prompt.text = ""
	for node: Label in _markers.values():
		_root.remove_child(node)
		node.queue_free()
	_markers.clear()
	_spot_points.clear()


# Re-applies the caption settings (size, speaker names, background).
func refresh() -> void:
	_layout()


func _left_of(a: Label, b: Label) -> bool:
	return a.position.x + a.size.x * 0.5 < b.position.x + b.size.x * 0.5


func _label(node_name: String, color: Color) -> Label:
	var out: Label = Label.new()
	out.name = node_name
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	out.add_theme_color_override("font_color", color)
	out.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	out.add_theme_constant_override("outline_size", 4)
	return out


func _apply_font(node: Control, base: int) -> void:
	node.add_theme_font_size_override("font_size", roundi(float(base) * SettingsService.settings.get_float("captions/size")))


func _layout() -> void:
	var canvas: Vector2 = _root.size
	for node: Control in [_name, _note, _hint, _prompt]:
		_apply_font(node, SMALL_FONT)
	_apply_font(_speaker, SMALL_FONT)
	_apply_font(_line, LINE_FONT)
	for node: Label in _markers.values():
		_apply_font(node, SMALL_FONT)

	_name.reset_size()
	_name.position = Vector2((canvas.x - _name.size.x) * 0.5, canvas.y * 0.5 + RING_RADIUS + 8.0)
	_note.custom_minimum_size = Vector2(LINE_WIDTH * 0.75, 0.0)
	_note.reset_size()
	_note.position = Vector2((canvas.x - _note.size.x) * 0.5, canvas.y * 0.5 + RING_RADIUS + 44.0)

	_speaker.text = tr(_speaker_key) if _speaker_key != "" else ""
	_speaker.visible = _speaker_key != "" and SettingsService.get_bool("captions/speaker_names")
	_line.text = tr(_line_key) if _line_key != "" else ""
	var style: StyleBoxFlat = _line_box.get_theme_stylebox("panel") as StyleBoxFlat
	style.bg_color = Color(0.0, 0.0, 0.0, SettingsService.settings.get_float("captions/background_opacity"))
	_line_box.reset_size()
	var box: Vector2 = _line_box.get_combined_minimum_size()
	# Above the captions' own place at the bottom edge.
	_line_box.position = Vector2((canvas.x - box.x) * 0.5, canvas.y - box.y - 72.0)

	_hint.reset_size()
	_hint.position = canvas - _hint.size - Vector2(24.0, 24.0)
	_top.reset_size()
	_top.position = Vector2((canvas.x - _top.size.x) * 0.5, 32.0)


func _box_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.7)
	style.border_color = TEXT_COLOR
	style.set_border_width_all(1)
	style.set_content_margin_all(8.0)
	return style


func _on_reticle_draw() -> void:
	# The line waits to be read: a wedge at its corner.
	if _line_box.visible:
		var at: Vector2 = _line_box.position + _line_box.size - Vector2(14.0, 14.0)
		var wedge: PackedVector2Array = PackedVector2Array([at + Vector2(-5.0, -5.0), at + Vector2(5.0, 0.0), at + Vector2(-5.0, 5.0)])
		_reticle.draw_colored_polygon(wedge, SPEAKER_COLOR)
	for at: Vector2 in _spot_points.values():
		_reticle.draw_arc(at, RING_RADIUS * 0.7, 0.0, TAU, 32, Color(TEXT_COLOR, 0.7), 2.0, true)
	var middle: Vector2 = _reticle.size * 0.5
	var dot: float = DOT_RADIUS * (1.8 if _on_target else 1.0)
	_reticle.draw_circle(middle, dot + 1.5, Color(0.0, 0.0, 0.0, 0.8))
	_reticle.draw_circle(middle, dot, TEXT_COLOR)
	if _fraction <= 0.0:
		return
	_reticle.draw_arc(middle, RING_RADIUS, 0.0, TAU, 40, Color(0.0, 0.0, 0.0, 0.6), 6.0, true)
	_reticle.draw_arc(middle, RING_RADIUS, -PI * 0.5, -PI * 0.5 + TAU * _fraction, 40, TEXT_COLOR, 3.0, true)
