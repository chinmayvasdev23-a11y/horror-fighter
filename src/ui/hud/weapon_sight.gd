class_name WeaponSight
extends Control
# The HUD of a mounted weapon (S3.15d), added to the CombatHud while the player
# is on one: a crosshair where the shot will be sent (bracketed when the aim
# assist has taken a lock point), and low on the screen the weapon's name, its
# ammo or the reload bar, and the buttons. It only draws what it is told.

const HINT_KEY: String = "HUD_WEAPON_HINT"
const RELOAD_KEY: String = "HUD_WEAPON_RELOADING"
const COLOR_AIM: Color = Color(0.95, 0.95, 0.95, 0.9)
const COLOR_ASSIST: Color = Color(1.0, 0.75, 0.2, 1.0)
const COLOR_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.7)
const ARM: float = 14.0
const GAP: float = 5.0
const BRACKET: float = 22.0
const BAR_SIZE: Vector2 = Vector2(180.0, 8.0)
const BOTTOM_MARGIN: int = 32

var _title: Label
var _status: Label
var _hint: Label
var _bar_back: ColorRect
var _bar_fill: ColorRect
# Where the crosshair is drawn, or null while the aim is off screen.
var _aim_at: Variant = null
var _assisted: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: VBoxContainer = VBoxContainer.new()
	box.name = "Readout"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_title = _line(box, 18)
	_status = _line(box, 22)
	_bar_back = ColorRect.new()
	_bar_back.color = COLOR_SHADOW
	_bar_back.custom_minimum_size = BAR_SIZE
	_bar_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar_fill = ColorRect.new()
	_bar_fill.color = COLOR_ASSIST
	_bar_fill.size = Vector2(0.0, BAR_SIZE.y)
	_bar_back.add_child(_bar_fill)
	box.add_child(_bar_back)
	_hint = _line(box, 14)
	add_child(box)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, BOTTOM_MARGIN)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN


# `reload` is 0..1 while reloading, below 0 otherwise. `aim_at` is the screen
# position of the aim (Vector2), or null.
func show_weapon(name_key: String, ammo: int, capacity: int, reload: float, aim_at: Variant, assisted: bool) -> void:
	_title.text = tr(name_key) if not name_key.is_empty() else ""
	_title.visible = not name_key.is_empty()
	var reloading: bool = reload >= 0.0
	_status.text = tr(RELOAD_KEY) if reloading else "%d / %d" % [ammo, capacity]
	_bar_back.visible = reloading
	_bar_fill.size = Vector2(BAR_SIZE.x * clampf(reload, 0.0, 1.0), BAR_SIZE.y)
	_hint.text = tr(HINT_KEY) % [CombatHud.key_text_for(InputActions.ATTACK_LIGHT), CombatHud.key_text_for(InputActions.INTERACT)]
	_aim_at = aim_at
	_assisted = assisted
	queue_redraw()


# What it shows, for tests.
func snapshot() -> Dictionary:
	return {"title": _title.text, "status": _status.text, "hint": _hint.text, "reloading": _bar_back.visible, "reload": _bar_fill.size.x / BAR_SIZE.x, "aim_at": _aim_at, "assisted": _assisted}


func _draw() -> void:
	if _aim_at == null:
		return
	var at: Vector2 = _aim_at
	var color: Color = COLOR_ASSIST if _assisted else COLOR_AIM
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(at + way * GAP, at + way * ARM, COLOR_SHADOW, 4.0)
		draw_line(at + way * GAP, at + way * ARM, color, 2.0)
	if _assisted:
		var box: Rect2 = Rect2(at - Vector2.ONE * BRACKET, Vector2.ONE * BRACKET * 2.0)
		draw_rect(box, COLOR_SHADOW, false, 4.0)
		draw_rect(box, color, false, 2.0)


func _line(parent: Node, font_size: int) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)
	return label
