class_name ComicPanelView
extends Control
# One revealed panel on screen (S5.6): its art layers, live 3D scene, lettering
# and frame, built from a ComicPanelDef. The control's own rect is where the
# panel is now; layout_to() places it and everything in it follows, so a bleed
# can grow it. ComicPresenter drives the reveal and the parallax.

# How far a layer of depth 1 moves at full parallax, in pixels at a 720 pixel
# high page.
const PARALLAX_PIXELS: float = 18.0
# Ink and frame lines get a point at least this often, so the boil bends them.
const LINE_SPACING: float = 36.0
# The live scene's viewport is never larger than this on a side.
const MAX_VIEWPORT: int = 2048
const INK: Color = Color(0.03, 0.02, 0.02)
const BOIL_SHADER: Shader = preload("res://src/presentation/comic/comic_line_boil.gdshader")

var def: ComicPanelDef = null
var frame_color: Color = Color(0.84, 0.81, 0.74)
# 0 to 1 through the reveal; hotspots answer only at 1.
var reveal: float = 0.0
var transition: StringName = ComicReveal.FADE
# Current parallax push, -1 to 1 on each axis.
var parallax: Vector2 = Vector2.ZERO
# Where the pointer hovers a hotspot (panel pixels), or INF.
var glint: Vector2 = Vector2(INF, INF)
# Collected hotspot rects (panel fractions), drawn as small marks.
var marks: Array[Rect2] = []

var _scale: float = 1.0
var _art: Control = null
var _words: Control = null
var _shade: ColorRect = null
var _frame: Line2D = null
# {"depth": float, "node": Node2D or TextureRect, "def": ComicLayerDef}
var _layers: Array[Dictionary] = []
var _live_viewport: SubViewport = null
var _live_picture: TextureRect = null
var _shape_material: ShaderMaterial = null
var _picture_material: ShaderMaterial = null
var _line_material: ShaderMaterial = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# Builds the children; call once, before the first layout_to().
func build(panel: ComicPanelDef, frame_tint: Color) -> void:
	def = panel
	frame_color = frame_tint
	name = "Panel_%s" % panel.panel_id
	_shape_material = _boil_material()
	_picture_material = _boil_material()
	_line_material = _boil_material()
	_art = Control.new()
	_art.name = "Art"
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.clip_contents = true
	add_child(_art)
	var background: ColorRect = ColorRect.new()
	background.name = "Background"
	background.color = panel.background
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.add_child(background)
	var live_added: bool = false
	for layer_def: ComicLayerDef in panel.layers:
		if layer_def == null:
			continue
		if not live_added and layer_def.depth > 0.0:
			_add_live(panel)
			live_added = true
		_add_layer(layer_def)
	if not live_added:
		_add_live(panel)
	_words = Control.new()
	_words.name = "Lettering"
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.draw.connect(_on_words_draw)
	_art.add_child(_words)
	_shade = ColorRect.new()
	_shade.name = "Shade"
	_shade.color = Color(0.0, 0.0, 0.0, 0.0)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_frame = Line2D.new()
	_frame.name = "Frame"
	_frame.closed = true
	_frame.default_color = frame_color
	_frame.material = _line_material
	_frame.visible = panel.frame_width > 0.0
	add_child(_frame)


# Line boil strength, 0 to 1 (the comfort settings).
func set_boil_scale(amount: float) -> void:
	var pixels: float = def.boil * _scale * clampf(amount, 0.0, 1.0)
	_shape_material.set_shader_parameter(&"vertex_amplitude", pixels)
	_line_material.set_shader_parameter(&"vertex_amplitude", pixels)
	_picture_material.set_shader_parameter(&"uv_amplitude", pixels)


# The boil now applied to shapes, in pixels (for tests).
func boil_pixels() -> float:
	var value: float = _shape_material.get_shader_parameter(&"vertex_amplitude")
	return value


# Places the panel at `area` (page layer pixels) and lays its contents out.
func layout_to(area: Rect2, pixel_scale: float) -> void:
	_scale = pixel_scale
	position = area.position
	var resized_now: bool = not size.is_equal_approx(area.size)
	size = area.size
	if not resized_now:
		return
	_art.size = area.size
	_shade.size = area.size
	_words.size = area.size
	var background: Control = _art.get_node("Background") as Control
	background.size = area.size
	for entry: Dictionary in _layers:
		var layer_def: ComicLayerDef = entry["def"]
		if layer_def.texture != null:
			continue
		var node: Node2D = entry["node"]
		var corners: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in layer_def.points:
			corners.append(point * area.size)
		var loop: PackedVector2Array = ComicInk.subdivide(corners, LINE_SPACING * pixel_scale)
		(node.get_child(0) as Polygon2D).polygon = loop
		if node.get_child_count() > 1:
			var ink: Line2D = node.get_child(1) as Line2D
			ink.points = loop
			ink.width = layer_def.ink_width * pixel_scale
	if _live_picture != null:
		_live_picture.size = area.size
	_frame.width = def.frame_width * pixel_scale
	var inset: float = _frame.width * 0.5
	_frame.points = ComicInk.subdivide(ComicInk.rect_corners(Rect2(Vector2(inset, inset), area.size - Vector2(inset, inset) * 2.0)), LINE_SPACING * pixel_scale)
	_place_layers()
	_words.queue_redraw()


# The live scene's resolution: the panel's largest size times how much the
# window stretches the page.
func set_live_resolution(panel_pixels: Vector2, screen_scale: float) -> void:
	if _live_viewport == null:
		return
	var wanted: Vector2 = panel_pixels * maxf(screen_scale, 0.1)
	var shrink: float = minf(1.0, float(MAX_VIEWPORT) / maxf(maxf(wanted.x, wanted.y), 1.0))
	_live_viewport.size = Vector2i(maxi(int(wanted.x * shrink), 2), maxi(int(wanted.y * shrink), 2))


func live_viewport() -> SubViewport:
	return _live_viewport


# The frame's strength and the reveal's darkening.
func set_look(frame_alpha: float, shade: float) -> void:
	_frame.self_modulate.a = frame_alpha
	_shade.color.a = shade


func set_parallax(push: Vector2) -> void:
	if push.is_equal_approx(parallax):
		return
	parallax = push
	_place_layers()


# How far a layer of `depth` sits from its place, in pixels.
func layer_offset(depth: float) -> Vector2:
	return parallax * depth * PARALLAX_PIXELS * _scale


# Where each layer is now, in the order of the definition (for tests).
func layer_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for entry: Dictionary in _layers:
		var layer_def: ComicLayerDef = entry["def"]
		out.append(layer_offset(layer_def.depth))
	return out


func refresh_words() -> void:
	if _words != null:
		_words.queue_redraw()


func _place_layers() -> void:
	for entry: Dictionary in _layers:
		var layer_def: ComicLayerDef = entry["def"]
		var offset: Vector2 = layer_offset(layer_def.depth)
		if layer_def.texture != null:
			# Overscanned by the largest push, so no edge shows.
			var margin: Vector2 = Vector2.ONE * PARALLAX_PIXELS * _scale * absf(layer_def.depth)
			var picture: TextureRect = entry["node"]
			picture.position = offset - margin
			picture.size = size + margin * 2.0
		else:
			var node: Node2D = entry["node"]
			node.position = offset


func _add_layer(layer_def: ComicLayerDef) -> void:
	if layer_def.texture != null:
		var picture: TextureRect = TextureRect.new()
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.texture = layer_def.texture
		picture.self_modulate = layer_def.color
		picture.material = _picture_material
		_art.add_child(picture)
		_layers.append({"def": layer_def, "node": picture})
		return
	var node: Node2D = Node2D.new()
	var fill: Polygon2D = Polygon2D.new()
	fill.color = layer_def.color
	fill.material = _shape_material
	node.add_child(fill)
	if layer_def.ink_width > 0.0:
		var ink: Line2D = Line2D.new()
		ink.closed = true
		ink.default_color = INK
		ink.material = _shape_material
		node.add_child(ink)
	_art.add_child(node)
	_layers.append({"def": layer_def, "node": node})


func _add_live(panel: ComicPanelDef) -> void:
	if panel.live_scene == null:
		return
	_live_viewport = SubViewport.new()
	_live_viewport.name = "Live"
	# Its own world, so the fight behind the page is not in the picture.
	_live_viewport.own_world_3d = true
	_live_viewport.transparent_bg = true
	_live_viewport.gui_disable_input = true
	_live_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_live_viewport.size = Vector2i(2, 2)
	_live_viewport.add_child(panel.live_scene.instantiate())
	_art.add_child(_live_viewport)
	_live_picture = TextureRect.new()
	_live_picture.name = "LivePicture"
	_live_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_live_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_live_picture.texture = _live_viewport.get_texture()
	_art.add_child(_live_picture)


func _boil_material() -> ShaderMaterial:
	var out: ShaderMaterial = ShaderMaterial.new()
	out.shader = BOIL_SHADER
	return out


# Sound-effect words, then the hotspot marks and glint over them.
func _on_words_draw() -> void:
	var font: Font = ThemeDB.fallback_font
	for word: ComicLetteringDef in def.lettering:
		if word == null:
			continue
		var text: String = tr(word.text_key)
		var size_px: int = maxi(int(round(float(word.font_size) * _scale)), 8)
		var extent: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px)
		var at: Vector2 = Vector2(-extent.x * 0.5, -extent.y * 0.5 + font.get_ascent(size_px))
		_words.draw_set_transform(word.position * size, deg_to_rad(word.rotation_deg))
		_words.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px, maxi(size_px / 6, 4), word.outline_color)
		_words.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px, word.color)
	_words.draw_set_transform(Vector2.ZERO)
	for mark: Rect2 in marks:
		var center: Vector2 = mark.get_center() * size
		_words.draw_arc(center, 9.0 * _scale, 0.0, TAU, 20, Color(0.95, 0.82, 0.35), 2.5 * _scale, true)
	if is_finite(glint.x):
		var arm: float = 11.0 * _scale
		var light: Color = Color(1.0, 0.97, 0.85, 0.9)
		_words.draw_line(glint + Vector2(-arm, 0.0), glint + Vector2(arm, 0.0), light, 1.5 * _scale, true)
		_words.draw_line(glint + Vector2(0.0, -arm), glint + Vector2(0.0, arm), light, 1.5 * _scale, true)
