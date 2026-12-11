class_name TelegraphOverlay
extends CanvasLayer
# Telegraph highlights, drawn above the distortion stack (S4.6, D-22, D-33).
# Only moves whose TelegraphCue has `glow` set get one; the 20 % distortion
# drop for every move is the stack's job. Whoever knows an attack's wind-up
# starts calls open(key, cue, screen_point) and then move_to() as the attacker
# moves (screen_point_of() turns a world position into one); the highlight
# closes itself at the first active frame. Layer 15: above the distortion (10),
# below the HUD (20), in front of the distortion so a highlight stays sharp.
# The ring and the diamond sigil are drawn with plain canvas calls (portable,
# no shader). Weapon trails need the weapon path and come with the presenter
# that supplies it.

const LAYER_INDEX: int = 15
const RING_WIDTH: float = 3.0
const SIGIL_RADIUS: float = 20.0

# Brightness cap for comfort/flash_reduction (see TelegraphHighlight).
var reduced: bool = false

var _highlights: Dictionary = {}
var _canvas: Control = null


func _init() -> void:
	layer = LAYER_INDEX
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.name = "HighlightCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_on_canvas_draw)


func _ready() -> void:
	reduced = SettingsService.get_bool("comfort/flash_reduction") or SettingsService.get_bool("comfort/photosensitivity_mode")
	SettingsService.changed.connect(_on_setting_changed)


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key == "comfort/flash_reduction" or key == "comfort/photosensitivity_mode":
		reduced = SettingsService.get_bool("comfort/flash_reduction") or SettingsService.get_bool("comfort/photosensitivity_mode")


func _process(delta: float) -> void:
	advance(delta / maxf(Engine.time_scale, 0.001))


# The screen position of a world point for `camera`; (INF, INF) when it is
# behind the camera, which open() and move_to() treat as "do not draw".
static func screen_point_of(camera: Camera3D, world_position: Vector3) -> Vector2:
	if camera == null or camera.is_position_behind(world_position):
		return Vector2(INF, INF)
	return camera.unproject_position(world_position)


# Opens a highlight for `key` (replacing one it already has). Returns false and
# draws nothing when the move does not glow.
func open(key: StringName, cue: TelegraphCue, screen_point: Vector2) -> bool:
	if cue == null or not cue.glow:
		return false
	var h: TelegraphHighlight = TelegraphHighlight.new()
	h.key = key
	h.danger = cue.danger
	h.lead_time = cue.lead_time
	h.point = screen_point
	_highlights[key] = h
	_canvas.queue_redraw()
	return true


func move_to(key: StringName, screen_point: Vector2) -> void:
	if _highlights.has(key):
		var h: TelegraphHighlight = _highlights[key]
		h.point = screen_point


# Ends a highlight early (the move was cancelled or interrupted): it fades.
func close(key: StringName) -> void:
	if _highlights.has(key):
		var h: TelegraphHighlight = _highlights[key]
		h.elapsed = maxf(h.elapsed, h.lead_time)


func has_highlight(key: StringName) -> bool:
	return _highlights.has(key)


func highlight_count() -> int:
	return _highlights.size()


func get_highlight(key: StringName) -> TelegraphHighlight:
	return _highlights.get(key) as TelegraphHighlight


func advance(delta: float) -> void:
	if _highlights.is_empty():
		return
	var done: Array[StringName] = []
	for key: StringName in _highlights:
		var h: TelegraphHighlight = _highlights[key]
		h.elapsed += delta
		if h.is_finished():
			done.append(key)
	for key: StringName in done:
		_highlights.erase(key)
	_canvas.queue_redraw()


func _on_canvas_draw() -> void:
	for key: StringName in _highlights:
		var h: TelegraphHighlight = _highlights[key]
		if not (is_finite(h.point.x) and is_finite(h.point.y)):
			continue
		var tint: Color = h.color()
		tint.a = h.alpha(reduced)
		var radius: float = h.radius()
		for i: int in h.ring_count():
			_canvas.draw_arc(h.point, radius * (1.0 - 0.3 * float(i)), 0.0, TAU, 48, tint, RING_WIDTH, true)
		if h.has_sigil():
			var size: float = SIGIL_RADIUS
			var corners: PackedVector2Array = PackedVector2Array([
				h.point + Vector2(0.0, -size), h.point + Vector2(size, 0.0),
				h.point + Vector2(0.0, size), h.point + Vector2(-size, 0.0),
				h.point + Vector2(0.0, -size),
			])
			_canvas.draw_polyline(corners, tint, RING_WIDTH, true)
