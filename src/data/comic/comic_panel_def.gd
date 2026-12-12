class_name ComicPanelDef
extends Resource
# One panel of a comic page (S5.6). `rect` is in fractions of the page (0 to
# 1); everything inside the panel (layers, balloons, lettering, hotspots) is in
# fractions of the panel. Art is layers back to front, each with a parallax
# depth; `live_scene` (a 3D scene with its own camera and light) is drawn in a
# viewport above the layers with depth of zero or less and below the others.

@export var panel_id: StringName = &""
@export var rect: Rect2 = Rect2(0.05, 0.05, 0.9, 0.9)
@export var background: Color = Color(0.2, 0.2, 0.22)
# Frame thickness in pixels at a 720 pixel high page; 0 draws no frame.
@export var frame_width: float = 5.0
# Line boil: how far lines wobble, in pixels at a 720 pixel high page.
@export var boil: float = 1.5
@export var layers: Array[ComicLayerDef] = []
@export var live_scene: PackedScene = null
@export var balloons: Array[ComicBalloonSlot] = []
@export var lettering: Array[ComicLetteringDef] = []
@export var hotspots: Array[ComicHotspotDef] = []


# The balloon slot for a speaker: their own, or else one for anybody.
func slot_for(speaker_key: String) -> ComicBalloonSlot:
	var fallback: ComicBalloonSlot = null
	for slot: ComicBalloonSlot in balloons:
		if slot == null:
			continue
		if slot.speaker_key == speaker_key:
			return slot
		if slot.speaker_key == "" and fallback == null:
			fallback = slot
	return fallback


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, panel_id != &"", "panel_id is empty")
	DataValidation.check(errors, ComicPanelDef.is_inside_unit(rect), "rect must have a size and lie inside the page")
	DataValidation.check(errors, frame_width >= 0.0, "frame_width must not be negative")
	DataValidation.check(errors, boil >= 0.0, "boil must not be negative")
	for i: int in layers.size():
		if layers[i] == null:
			errors.append("layer %d is empty" % i)
		else:
			DataValidation.merge(errors, "layer %d" % i, layers[i].validate())
	for i: int in balloons.size():
		if balloons[i] == null:
			errors.append("balloon %d is empty" % i)
		else:
			DataValidation.merge(errors, "balloon %d" % i, balloons[i].validate())
	for i: int in lettering.size():
		if lettering[i] == null:
			errors.append("lettering %d is empty" % i)
		else:
			DataValidation.merge(errors, "lettering %d" % i, lettering[i].validate())
	for i: int in hotspots.size():
		if hotspots[i] == null:
			errors.append("hotspot %d is empty" % i)
		else:
			DataValidation.merge(errors, "hotspot %d" % i, hotspots[i].validate())
	return errors


# True for a rect with a positive size inside the unit square.
static func is_inside_unit(area: Rect2) -> bool:
	return area.size.x > 0.0 and area.size.y > 0.0 and area.position.x >= 0.0 and area.position.y >= 0.0 \
			and area.end.x <= 1.0001 and area.end.y <= 1.0001
