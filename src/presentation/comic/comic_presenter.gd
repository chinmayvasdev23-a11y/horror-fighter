class_name ComicPresenter
extends CanvasLayer
# Comic pages on screen (S5.6, technical design §11.4): panels revealed one by
# one with a transition, parallax and line boil, live 3D panels, speech
# balloons fitted to their text, sound-effect lettering, hidden collectibles
# and choices. ComicStage connects it to a Sequencer: the stage calls show_*()
# and the presenter answers with signals; it decides nothing about the story.
# Layer 22: above the HUD (20), below the captions (25) and the menus (50).
# Time: _process() calls advance(); tests and captures call advance() or
# complete_reveals() themselves.

# A game action was pressed while a page is up.
signal action_pressed(action: StringName)
signal skip_requested
signal choice_selected(index: int)
signal hotspot_found(collectible_id: StringName)

const LAYER_INDEX: int = 22
# Sizes below are in pixels at a page this high.
const REFERENCE_HEIGHT: float = 720.0
# The page keeps this shape whatever the screen, so art keeps its proportions.
const PAGE_ASPECT: float = 16.0 / 9.0
const PAGE_MARGIN: float = 14.0
const BALLOON_FONT: int = 24
# Balloon text never shrinks below the captions' own size (D-49), worked out
# the way `CaptionView` does it, so a long line reads at least as large as the
# captions the player set up.
const BALLOON_MIN_FONT: int = CaptionView.BASE_FONT_SIZE
# Where a line goes when its panel has no slot for it (page fractions).
const DEFAULT_LINE_AREA: Rect2 = Rect2(0.2, 0.72, 0.6, 0.25)
# Panels already read are dimmed to this.
const READ_DIM: Color = Color(0.68, 0.68, 0.68)
# Seconds a page takes to turn or fade away.
const PAGE_LEAVE_TIME: float = 0.6
const CURSOR_SPEED: float = 520.0
# The slow drift that keeps a still page alive: seconds per loop and its size.
const DRIFT_PERIOD: float = 11.0
const DRIFT_SIZE: float = 0.35
const HINT_COLOR: Color = Color(0.93, 0.9, 0.84)

# Values for the {placeholders} of line texts (D-53), already translated.
var text_fill: Dictionary = {}

var _pages: Dictionary = {}
var _found: Dictionary = {}
var _page: ComicPageDef = null
var _current: StringName = &""
# panel_id -> ComicPanelView, on the current page.
var _views: Dictionary = {}

var _root: Control = null
var _paper: ColorRect = null
var _sheet: Control = null
var _leaving: Control = null
var _leave_time: float = 0.0
var _leave_turns: bool = false
var _balloon: ComicBalloon = null
var _line_key: String = ""
var _speaker_key: String = ""
var _hint: Label = null
var _hint_action: StringName = &""
var _overlay: Control = null
var _choice_box: PanelContainer = null
var _choice_buttons: Array[Button] = []
var _choice_bar: ProgressBar = null
var _choice_seconds: float = 0.0
var _choice_left: float = 0.0
var _time: float = 0.0
var _pointer: Vector2 = Vector2.ZERO
var _cursor: Vector2 = Vector2.ZERO
var _cursor_on: bool = false
# Stick and trigger actions now held, so motion events press only once.
var _held: Dictionary = {}


func _init() -> void:
	layer = LAYER_INDEX
	_root = Control.new()
	_root.name = "Comic"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_paper = ColorRect.new()
	_paper.name = "Paper"
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_paper)
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet = _new_sheet()
	_root.add_child(_sheet)
	_balloon = ComicBalloon.new()
	_balloon.name = "Balloon"
	_balloon.visible = false
	_root.add_child(_balloon)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.visible = false
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_color_override("font_color", HINT_COLOR)
	_hint.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	_hint.add_theme_constant_override("outline_size", 4)
	_root.add_child(_hint)
	_overlay = Control.new()
	_overlay.name = "Marks"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_on_overlay_draw)
	_root.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.resized.connect(_relayout)


func _ready() -> void:
	SettingsService.changed.connect(_on_setting_changed)


func _exit_tree() -> void:
	if SettingsService.changed.is_connected(_on_setting_changed):
		SettingsService.changed.disconnect(_on_setting_changed)


# Makes a page known to show_panel().
func add_page(page: ComicPageDef) -> void:
	_pages[page.page_id] = page


# Collectibles already found (from the save); their hotspots stay quiet.
func set_found(collectible_ids: Array) -> void:
	for id: Variant in collectible_ids:
		_found[StringName(str(id))] = true


func is_found(collectible_id: StringName) -> bool:
	return _found.has(collectible_id)


func is_open() -> bool:
	return _root.visible


func current_page_id() -> StringName:
	return _page.page_id if _page != null else &""


func current_panel_id() -> StringName:
	return _current


# The panels on the current page, in the order they were revealed.
func revealed_panels() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in _views.keys():
		out.append(id)
	return out


func panel_view(panel_id: StringName) -> ComicPanelView:
	return _views.get(panel_id) as ComicPanelView


# Where the page lies on screen.
func page_rect() -> Rect2:
	var room: Rect2 = Rect2(Vector2.ZERO, _root.size).grow(-PAGE_MARGIN)
	var size_px: Vector2 = Vector2(room.size.x, room.size.x / PAGE_ASPECT)
	if size_px.y > room.size.y:
		size_px = Vector2(room.size.y * PAGE_ASPECT, room.size.y)
	return Rect2(room.get_center() - size_px * 0.5, size_px)


# Pixels per reference pixel.
func pixel_scale() -> float:
	return maxf(page_rect().size.y / REFERENCE_HEIGHT, 0.1)


# Where a panel lies once revealed (a bleed covers the whole page).
func panel_rect(panel_id: StringName) -> Rect2:
	var view: ComicPanelView = panel_view(panel_id)
	if view == null:
		return Rect2()
	return ComicReveal.sample(view.transition, 1.0, _frame_rect(view.def), page_rect()).rect


# Reveals a panel. A panel of another page turns the old page away first; a
# panel already on the page only becomes the current one again. Returns false
# for a page or panel nobody added.
func show_panel(page_id: StringName, panel_id: StringName, transition: StringName) -> bool:
	var page: ComicPageDef = _pages.get(page_id) as ComicPageDef
	var def: ComicPanelDef = page.panel(panel_id) if page != null else null
	if def == null:
		push_warning("ComicPresenter: no panel %s on page %s" % [panel_id, page_id])
		return false
	if not ComicReveal.TRANSITIONS.has(transition):
		push_warning("ComicPresenter: unknown transition %s, fading" % transition)
	_open()
	if page != _page:
		if _page != null:
			_turn_away(ComicReveal.resolved(transition) == ComicReveal.PAGE_TURN)
		_page = page
		_paper.color = page.paper
	var view: ComicPanelView = panel_view(panel_id)
	if view == null:
		view = ComicPanelView.new()
		view.build(def, page.frame_color)
		view.transition = ComicReveal.resolved(transition)
		_views[panel_id] = view
		_sheet.add_child(view)
		var largest: Vector2 = ComicReveal.sample(view.transition, 1.0, _frame_rect(def), page_rect()).rect.size
		view.layout_to(Rect2(_frame_rect(def).position, largest), pixel_scale())
		view.set_live_resolution(largest, _screen_scale())
		view.set_boil_scale(_boil_scale())
	_current = panel_id
	for id: StringName in _views.keys():
		var other: ComicPanelView = _views[id]
		other.self_modulate = Color.WHITE
		other.modulate = Color(READ_DIM.r, READ_DIM.g, READ_DIM.b) if id != panel_id else Color.WHITE
	_apply(view)
	return true


# Puts a line in a balloon by its speaker, in the current panel.
func show_line(speaker_key: String, text_key: String) -> void:
	_open()
	_speaker_key = speaker_key
	_line_key = text_key
	_layout_balloon()


func hide_line() -> void:
	_line_key = ""
	_speaker_key = ""
	_balloon.visible = false


func balloon() -> ComicBalloon:
	return _balloon


func show_input_hint(action: StringName) -> void:
	_open()
	_hint_action = action
	_hint.visible = true
	_layout_hint()


func hide_input_hint() -> void:
	_hint_action = &""
	_hint.visible = false


func hint_text() -> String:
	return _hint.text if _hint.visible else ""


# Offers the options; choice_selected(index) answers. With `seconds` above 0 a
# bar runs down (the sequencer picks the default when it is empty).
func show_choice(prompt_key: String, options: Array[ChoiceOption], default_index: int, seconds: float) -> void:
	hide_choice()
	_open()
	_choice_seconds = maxf(seconds, 0.0)
	_choice_left = _choice_seconds
	_choice_box = PanelContainer.new()
	_choice_box.name = "Choice"
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.02, 0.02, 0.94)
	style.border_color = HINT_COLOR
	style.set_border_width_all(2)
	style.set_content_margin_all(14.0)
	_choice_box.add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_choice_box.add_child(column)
	var font_size: int = _text_size(BALLOON_FONT)
	if prompt_key != "":
		var prompt: Label = Label.new()
		prompt.text = tr(prompt_key)
		prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		prompt.custom_minimum_size = Vector2(page_rect().size.x * 0.4, 0.0)
		prompt.add_theme_font_size_override("font_size", font_size)
		column.add_child(prompt)
	for i: int in options.size():
		var button: Button = Button.new()
		button.text = tr(options[i].text_key)
		button.add_theme_font_size_override("font_size", font_size)
		button.pressed.connect(_on_choice_pressed.bind(i))
		column.add_child(button)
		_choice_buttons.append(button)
	if _choice_seconds > 0.0:
		_choice_bar = ProgressBar.new()
		_choice_bar.show_percentage = false
		_choice_bar.max_value = 1.0
		_choice_bar.step = 0.0
		_choice_bar.value = 1.0
		_choice_bar.custom_minimum_size = Vector2(page_rect().size.x * 0.4, 6.0)
		column.add_child(_choice_bar)
	_root.add_child(_choice_box)
	_root.move_child(_choice_box, _overlay.get_index())
	_layout_choice()
	_overlay.queue_redraw()
	var focus: int = default_index if default_index >= 0 and default_index < _choice_buttons.size() else 0
	if not _choice_buttons.is_empty() and _choice_box.is_inside_tree():
		_choice_buttons[focus].grab_focus()


func hide_choice() -> void:
	if _choice_box != null:
		_root.remove_child(_choice_box)
		_choice_box.queue_free()
	_choice_box = null
	_choice_bar = null
	_choice_buttons.clear()
	_overlay.queue_redraw()


func choice_buttons() -> Array[Button]:
	return _choice_buttons


# Share of the choice timer left, 0 to 1 (0 when there is none).
func choice_time_left() -> float:
	return _choice_left / _choice_seconds if _choice_seconds > 0.0 and _choice_box != null else 0.0


# Takes the page off the screen. What was found stays found.
func close() -> void:
	hide_line()
	hide_input_hint()
	hide_choice()
	_drop_leaving()
	for child: Node in _sheet.get_children():
		_sheet.remove_child(child)
		child.queue_free()
	_views.clear()
	_page = null
	_current = &""
	_held.clear()
	_cursor_on = false
	_pointer = Vector2.ZERO
	_root.visible = false


# Looks at a screen point: finds a collectible hidden there, on the top-most
# revealed panel under the point. Returns its id, or empty.
func examine_at(point: Vector2) -> StringName:
	var view: ComicPanelView = _panel_under(point)
	if view == null:
		return &""
	var spot: ComicHotspotDef = _hotspot_under(view, point)
	if spot == null:
		return &""
	_found[spot.collectible_id] = true
	view.marks.append(spot.rect)
	view.glint = Vector2(INF, INF)
	view.refresh_words()
	hotspot_found.emit(spot.collectible_id)
	return spot.collectible_id


# Finishes every running transition at once.
func complete_reveals() -> void:
	_drop_leaving()
	for id: StringName in _views.keys():
		var view: ComicPanelView = _views[id]
		view.reveal = 1.0
		_apply(view)


func is_revealing() -> bool:
	if _leaving != null:
		return true
	for id: StringName in _views.keys():
		var view: ComicPanelView = _views[id]
		if view.reveal < 1.0:
			return true
	return false


# Moves reveals, parallax, the leaving page, the choice timer and the cursor on
# by `delta` seconds.
func advance(delta: float) -> void:
	if not is_open():
		return
	_time += delta
	var steer: Vector2 = Input.get_vector(InputActions.CAMERA_LEFT, InputActions.CAMERA_RIGHT, InputActions.CAMERA_UP, InputActions.CAMERA_DOWN)
	if steer != Vector2.ZERO:
		_move_cursor(steer * CURSOR_SPEED * pixel_scale() * delta)
	var push: Vector2 = _push()
	for id: StringName in _views.keys():
		var view: ComicPanelView = _views[id]
		view.set_parallax(push)
		if view.reveal < 1.0:
			view.reveal = minf(view.reveal + delta / ComicReveal.duration(view.transition), 1.0)
			_apply(view)
	_advance_leaving(delta)
	if _choice_box != null and _choice_seconds > 0.0:
		_choice_left = maxf(_choice_left - delta, 0.0)
		_choice_bar.value = choice_time_left()
	_overlay.queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventMouseMotion:
		_on_pointer((event as InputEventMouseMotion).position)
		return
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.pressed and click.button_index == MOUSE_BUTTON_LEFT and examine_at(click.position) != &"":
			get_viewport().set_input_as_handled()
			return
	for action: StringName in InputActions.all_actions():
		if not InputMap.has_action(action):
			continue
		if event.is_action_released(action):
			_held.erase(action)
		elif event.is_action_pressed(action) and not _held.has(action):
			if event is InputEventJoypadMotion:
				_held[action] = true
			# The pad's examine button works where its cursor is.
			if action == InputActions.ATTACK_LIGHT and _cursor_on and not event is InputEventMouseButton:
				examine_at(_cursor)
			if action == InputActions.SKIP:
				skip_requested.emit()
			action_pressed.emit(action)


func _open() -> void:
	if _root.visible:
		return
	_root.visible = true
	_time = 0.0


func _new_sheet() -> Control:
	var sheet: Control = Control.new()
	sheet.name = "Sheet"
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sheet


# The old page stays on top while it folds or fades away.
func _turn_away(turns: bool) -> void:
	_drop_leaving()
	_leaving = _sheet
	_leave_time = 0.0
	_leave_turns = turns
	var backing: ColorRect = ColorRect.new()
	backing.color = _paper.color
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backing.position = page_rect().position
	backing.size = page_rect().size
	_leaving.add_child(backing)
	_leaving.move_child(backing, 0)
	_leaving.pivot_offset = Vector2(page_rect().position.x, page_rect().get_center().y)
	_sheet = _new_sheet()
	_root.add_child(_sheet)
	_root.move_child(_sheet, _leaving.get_index())
	_views.clear()
	_current = &""


func _advance_leaving(delta: float) -> void:
	if _leaving == null:
		return
	_leave_time += delta
	var k: float = smoothstep(0.0, 1.0, _leave_time / PAGE_LEAVE_TIME)
	if _leave_turns:
		_leaving.scale.x = maxf(1.0 - k, 0.001)
		var light: float = 1.0 - ComicReveal.TURN_SHADE * k
		_leaving.modulate = Color(light, light, light)
	else:
		_leaving.modulate.a = 1.0 - k
	if _leave_time >= PAGE_LEAVE_TIME:
		_drop_leaving()


func _drop_leaving() -> void:
	if _leaving == null:
		return
	_root.remove_child(_leaving)
	_leaving.queue_free()
	_leaving = null


# The panel's framed place on the page, from its fractions.
func _frame_rect(def: ComicPanelDef) -> Rect2:
	var page: Rect2 = page_rect()
	return Rect2(page.position + def.rect.position * page.size, def.rect.size * page.size)


func _apply(view: ComicPanelView) -> void:
	var now: ComicReveal = ComicReveal.sample(view.transition, view.reveal, _frame_rect(view.def), page_rect())
	view.layout_to(now.rect, pixel_scale())
	view.modulate.a = now.alpha
	view.pivot_offset = Vector2(0.0, now.rect.size.y * 0.5)
	view.scale.x = maxf(now.turn, 0.001)
	view.set_look(now.frame_alpha, now.shade)
	if view.transition == ComicReveal.BLEED:
		# A bleeding panel breaks out over the ones before it.
		_sheet.move_child(view, -1)


func _relayout() -> void:
	for id: StringName in _views.keys():
		var view: ComicPanelView = _views[id]
		var largest: Vector2 = panel_rect(id).size
		view.set_live_resolution(largest, _screen_scale())
		_apply(view)
		view.set_boil_scale(_boil_scale())
	if _line_key != "":
		_layout_balloon()
	if _hint.visible:
		_layout_hint()
	if _choice_box != null:
		_layout_choice()


func _layout_balloon() -> void:
	var page: Rect2 = page_rect()
	var area: Rect2 = Rect2(page.position + DEFAULT_LINE_AREA.position * page.size, DEFAULT_LINE_AREA.size * page.size)
	# Not finite: no speaker in the picture, so no tail.
	var aim: Vector2 = Vector2(INF, INF)
	_balloon.balloon_style = ComicBalloonSlot.BalloonStyle.NARRATION if _speaker_key == "" else ComicBalloonSlot.BalloonStyle.SPEECH
	var view: ComicPanelView = panel_view(_current)
	if view != null:
		var slot: ComicBalloonSlot = view.def.slot_for(_speaker_key)
		if slot != null:
			var panel: Rect2 = panel_rect(_current)
			area = Rect2(panel.position + slot.rect.position * panel.size, slot.rect.size * panel.size)
			aim = panel.position + slot.tail * panel.size
			_balloon.balloon_style = slot.style
	_balloon.words = tr(_line_key)
	if not text_fill.is_empty():
		_balloon.words = _balloon.words.format(text_fill)
	_balloon.speaker = tr(_speaker_key) if _speaker_key != "" and SettingsService.get_bool("captions/speaker_names") else ""
	_balloon.size = _root.size
	_balloon.visible = true
	_balloon.layout(area, aim, page, ThemeDB.fallback_font, _text_size(BALLOON_FONT), balloon_min_font(), pixel_scale())


# Balloon and choice text follows the caption size setting, the smallest size
# included: a player who asks for large text never gets less than that.
func _text_size(reference: int) -> int:
	return int(round(float(reference) * pixel_scale() * SettingsService.settings.get_float("captions/size")))


# The smallest balloon text: the caption size as `CaptionView` draws it, or the
# same size scaled with the page when that is larger.
func balloon_min_font() -> int:
	var caption: int = roundi(float(BALLOON_MIN_FONT) * SettingsService.settings.get_float("captions/size"))
	return maxi(caption, _text_size(BALLOON_MIN_FONT))


func _layout_hint() -> void:
	_hint.text = tr("COMIC_CONTINUE_HINT") % _binding_names(_hint_action)
	_hint.add_theme_font_size_override("font_size", int(round(18.0 * pixel_scale())))
	_hint.reset_size()
	_hint.position = page_rect().end - _hint.get_minimum_size() - Vector2(40.0, 14.0) * pixel_scale()


# The first keyboard or mouse binding and the first gamepad binding.
func _binding_names(action: StringName) -> String:
	var keys: String = ""
	var pad: String = ""
	if InputMap.has_action(action):
		for event: InputEvent in InputMap.action_get_events(action):
			var text: String = InputNames.binding_text(InputActions.event_to_dict(event), tr)
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				if pad == "":
					pad = text
			elif keys == "":
				keys = text
	if keys != "" and pad != "":
		return "%s / %s" % [keys, pad]
	return keys + pad


func _layout_choice() -> void:
	var view: ComicPanelView = panel_view(_current)
	var page: Rect2 = page_rect()
	var panel: Rect2 = panel_rect(_current) if view != null else page
	_choice_box.reset_size()
	var box: Vector2 = _choice_box.get_combined_minimum_size()
	var at: Vector2 = Vector2(panel.get_center().x - box.x * 0.5, panel.end.y - box.y - 24.0 * pixel_scale())
	at.x = clampf(at.x, page.position.x, maxf(page.end.x - box.x, page.position.x))
	at.y = clampf(at.y, page.position.y, maxf(page.end.y - box.y, page.position.y))
	_choice_box.position = at


func _panel_under(point: Vector2) -> ComicPanelView:
	if _leaving != null:
		return null
	var children: Array[Node] = _sheet.get_children()
	for i: int in range(children.size() - 1, -1, -1):
		var view: ComicPanelView = children[i] as ComicPanelView
		if view != null and Rect2(view.position, view.size).has_point(point):
			return view if view.reveal >= 1.0 else null
	return null


# The hotspot under `point` that has not been found yet.
func _hotspot_under(view: ComicPanelView, point: Vector2) -> ComicHotspotDef:
	var local: Vector2 = (point - view.position) / view.size
	for spot: ComicHotspotDef in view.def.hotspots:
		if spot != null and spot.rect.has_point(local) and not _found.has(spot.collectible_id):
			return spot
	return null


func _on_pointer(point: Vector2) -> void:
	_cursor = point
	_cursor_on = false
	var half: Vector2 = _root.size * 0.5
	if half.x > 0.0 and half.y > 0.0:
		_pointer = ((point - half) / half).clampf(-1.0, 1.0)
	_update_glint(point)


func _move_cursor(step: Vector2) -> void:
	if not _cursor_on:
		_cursor = page_rect().get_center()
		_cursor_on = true
	var page: Rect2 = page_rect()
	_cursor = _cursor.clamp(page.position, page.end) + step
	_cursor = _cursor.clamp(page.position, page.end)
	_pointer = ((_cursor - page.get_center()) / (page.size * 0.5)).clampf(-1.0, 1.0)
	_update_glint(_cursor)


# A glint shows only while the pointer is over something hidden.
func _update_glint(point: Vector2) -> void:
	var over: ComicPanelView = _panel_under(point)
	for id: StringName in _views.keys():
		var view: ComicPanelView = _views[id]
		var at: Vector2 = Vector2(INF, INF)
		if view == over and _hotspot_under(view, point) != null:
			at = point - view.position
		if view.glint != at:
			view.glint = at
			view.refresh_words()


# Parallax: the pointer plus a slow drift, scaled by the camera-motion comfort
# setting.
func _push() -> Vector2:
	var phase: float = TAU * _time / DRIFT_PERIOD
	var drift: Vector2 = Vector2(sin(phase), sin(phase * 2.0) * 0.5) * DRIFT_SIZE
	var amount: float = SettingsService.settings.get_float("comfort/camera_shake")
	return (_pointer + drift).clampf(-1.0, 1.0) * amount


# Line boil is a distortion, so its comfort sliders still it.
func _boil_scale() -> float:
	return SettingsService.settings.get_float("comfort/distortion") * SettingsService.settings.get_float("comfort/warp")


# Screen pixels per canvas pixel (the window stretches the 720p canvas).
func _screen_scale() -> float:
	if not is_inside_tree():
		return 1.0
	return get_viewport().get_stretch_transform().get_scale().y


# What sits over the page: the "read on" wedge and the pad's cursor.
func _on_overlay_draw() -> void:
	var page: Rect2 = page_rect()
	var s: float = pixel_scale()
	if _choice_box == null and not is_revealing() and _current != &"":
		var at: Vector2 = page.end - Vector2(20.0, 22.0) * s + Vector2(0.0, sin(_time * 4.0) * 2.0) * s
		var wedge: PackedVector2Array = PackedVector2Array([at + Vector2(-7.0, -6.0) * s, at + Vector2(7.0, 0.0) * s, at + Vector2(-7.0, 6.0) * s])
		_overlay.draw_colored_polygon(wedge, HINT_COLOR)
	if _cursor_on:
		_overlay.draw_arc(_cursor, 10.0 * s, 0.0, TAU, 24, Color(0.0, 0.0, 0.0), 4.0 * s, true)
		_overlay.draw_arc(_cursor, 10.0 * s, 0.0, TAU, 24, HINT_COLOR, 2.0 * s, true)


func _on_choice_pressed(index: int) -> void:
	choice_selected.emit(index)


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key.begins_with("comfort/"):
		for id: StringName in _views.keys():
			var view: ComicPanelView = _views[id]
			view.set_boil_scale(_boil_scale())
	elif key.begins_with("captions/") and _line_key != "":
		_layout_balloon()
