class_name ComicBalloon
extends Control
# One speech balloon (S5.6): sized to its text (ComicTextFit), with a tail to
# the speaker. It covers the whole page and draws in screen pixels; layout() is
# pure arithmetic and _draw() only paints what layout() worked out.

# The body grows by 2^(1/4) around its text, so a superellipse of power 4
# holds the text's corners.
const CORNER_FACTOR: float = 1.1893
const PADDING: float = 10.0
const OUTLINE: float = 3.0
const TAIL_HALF_WIDTH: float = 16.0
const TAIL_MAX_LENGTH: float = 150.0
const INK: Color = Color(0.03, 0.02, 0.02)
const PAPER: Color = Color(0.93, 0.9, 0.84)
const NARRATION_PAPER: Color = Color(0.86, 0.76, 0.5)
const SPEAKER_TEXT: Color = Color(0.95, 0.86, 0.6)
# The length of one bump of a thought cloud and one spike of a shout, and how
# far they reach out, in pixels.
const BUMP_LENGTH: float = 38.0
const SPIKE_LENGTH: float = 34.0
const BUMP_DEPTH: float = 9.0
const SPIKE_DEPTH: float = 18.0
# A balloon whose text does not fit its area may grow to this share of the page
# width before it grows taller.
const WIDE_SHARE: float = 0.55
# Room left between a balloon and what its tail points at, for the tail.
const SPEAKER_GAP: float = 34.0

var balloon_style: ComicBalloonSlot.BalloonStyle = ComicBalloonSlot.BalloonStyle.SPEECH
var words: String = ""
var speaker: String = ""
# The balloon's body and its text block, in this control's pixels.
var body: Rect2 = Rect2()
var text_rect: Rect2 = Rect2()
var outline: PackedVector2Array = PackedVector2Array()
# Empty when there is no tail.
var tail: PackedVector2Array = PackedVector2Array()
var target: Vector2 = Vector2.ZERO
var fitted: ComicTextFit = null

var _font: Font = null
var _scale: float = 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# `area` is the most room the balloon may take, `aim` what the tail points at
# (not finite when no one is pointed at), `bounds` the screen area it must stay
# in. A balloon that would sit on `aim` steps aside when there is room, so the
# speaker stays in view and keeps a tail.
func layout(area: Rect2, aim: Vector2, bounds: Rect2, font: Font, max_font: int, min_font: int, pixel_scale: float) -> void:
	_font = font
	_scale = pixel_scale
	target = aim
	var narration: bool = balloon_style == ComicBalloonSlot.BalloonStyle.NARRATION
	var factor: float = 1.0 if narration else CORNER_FACTOR
	var pad: float = PADDING * pixel_scale
	var room: Vector2 = Vector2(maxf(area.size.x / factor - pad * 2.0, 40.0), maxf(area.size.y / factor - pad * 2.0, 20.0))
	fitted = ComicTextFit.fit(font, words, room, max_font, min_font)
	var widest: float = bounds.size.x * WIDE_SHARE / factor - pad * 2.0
	if not fitted.fits and widest > room.x:
		fitted = ComicTextFit.fit(font, words, Vector2(widest, room.y), max_font, min_font)
	var body_size: Vector2 = (fitted.text_size + Vector2(pad, pad) * 2.0) * factor
	var center: Vector2 = area.get_center()
	var half: Vector2 = body_size * 0.5
	# Keep the whole shape, spikes and the speaker's name tag included, on
	# screen.
	var reach: Vector2 = half + Vector2.ONE * _depth() * pixel_scale
	var room_bounds: Rect2 = bounds.grow_side(SIDE_TOP, -speaker_tag_size().y)
	center.x = clampf(center.x, room_bounds.position.x + reach.x, maxf(room_bounds.end.x - reach.x, room_bounds.position.x + reach.x))
	center.y = clampf(center.y, room_bounds.position.y + reach.y, maxf(room_bounds.end.y - reach.y, room_bounds.position.y + reach.y))
	if not narration and aim.is_finite():
		center = ComicBalloon.clear_of(center, reach, aim, SPEAKER_GAP * pixel_scale, room_bounds)
	body = Rect2(center - half, body_size)
	text_rect = Rect2(center - fitted.text_size * 0.5, fitted.text_size)
	outline = ComicBalloon.body_outline(body, balloon_style, pixel_scale)
	tail = PackedVector2Array()
	if not narration and aim.is_finite():
		tail = ComicBalloon.tail_outline(body, aim, TAIL_HALF_WIDTH * pixel_scale, TAIL_MAX_LENGTH * pixel_scale)
	queue_redraw()


# Where to put a balloon reaching `reach` from `center` so that it leaves `gap`
# around `aim`: the shortest move left or right that stays inside `bounds`
# (beside the speaker, the balloon hides less of them), else the shortest move
# down or up, or `center` unchanged when it is already clear or nothing fits.
static func clear_of(center: Vector2, reach: Vector2, aim: Vector2, gap: float, bounds: Rect2) -> Vector2:
	var keep_out: Vector2 = reach + Vector2(gap, gap)
	if absf(aim.x - center.x) >= keep_out.x or absf(aim.y - center.y) >= keep_out.y:
		return center
	var sideways: Array[Vector2] = [Vector2(aim.x - keep_out.x, center.y), Vector2(aim.x + keep_out.x, center.y)]
	var vertical: Array[Vector2] = [Vector2(center.x, aim.y + keep_out.y), Vector2(center.x, aim.y - keep_out.y)]
	var allowed: Rect2 = Rect2(bounds.position + reach, bounds.size - reach * 2.0).grow(0.5)
	for moves: Array[Vector2] in [sideways, vertical]:
		var best: Vector2 = center
		var shortest: float = INF
		for move: Vector2 in moves:
			if allowed.has_point(move) and center.distance_to(move) < shortest:
				shortest = center.distance_to(move)
				best = move
		if shortest < INF:
			return best
	return center


static func body_outline(area: Rect2, shape: ComicBalloonSlot.BalloonStyle, pixel_scale: float = 1.0) -> PackedVector2Array:
	if shape == ComicBalloonSlot.BalloonStyle.NARRATION:
		return ComicInk.rect_corners(area)
	var smooth: PackedVector2Array = PackedVector2Array()
	for i: int in 96:
		smooth.append(ComicInk.superellipse_point(area, TAU * float(i) / 96.0))
	if shape == ComicBalloonSlot.BalloonStyle.THOUGHT:
		return ComicBalloon.scalloped(smooth, BUMP_LENGTH * pixel_scale, BUMP_DEPTH * pixel_scale, false)
	if shape == ComicBalloonSlot.BalloonStyle.SHOUT:
		return ComicBalloon.scalloped(smooth, SPIKE_LENGTH * pixel_scale, SPIKE_DEPTH * pixel_scale, true)
	return smooth


# Pushes the closed loop outwards in even bumps (or spikes) about `length` long
# and `depth` high. Spaced by distance along the loop, so a wide balloon gets
# the same bumps along its top as at its ends. Never goes inside the loop.
static func scalloped(loop: PackedVector2Array, length: float, depth: float, pointed: bool) -> PackedVector2Array:
	var total: float = 0.0
	for i: int in loop.size():
		total += loop[i].distance_to(loop[(i + 1) % loop.size()])
	var count: int = maxi(roundi(total / maxf(length, 1.0)), 8)
	var per: int = 2 if pointed else 8
	var samples: int = count * per
	var out: PackedVector2Array = PackedVector2Array()
	var segment: int = 0
	var walked: float = 0.0
	for k: int in samples:
		var at: float = total * float(k) / float(samples)
		var span: float = loop[segment].distance_to(loop[(segment + 1) % loop.size()])
		while at > walked + span and segment < loop.size() - 1:
			walked += span
			segment += 1
			span = loop[segment].distance_to(loop[(segment + 1) % loop.size()])
		var a: Vector2 = loop[segment]
		var b: Vector2 = loop[(segment + 1) % loop.size()]
		var point: Vector2 = a.lerp(b, clampf((at - walked) / maxf(span, 0.001), 0.0, 1.0))
		# The loop runs clockwise on screen (y down), so this points outwards.
		var outward: Vector2 = (b - a).normalized().orthogonal()
		var phase: float = float(k % per) / float(per)
		var height: float = (1.0 if k % 2 == 1 else 0.0) if pointed else sin(PI * phase)
		out.append(point + outward * depth * height)
	return out


# A wedge from the body's edge towards `aim`; empty when `aim` is on or in the
# body. A far speaker gets a tail that points their way without reaching them.
static func tail_outline(area: Rect2, aim: Vector2, half_width: float, max_length: float) -> PackedVector2Array:
	var direction: Vector2 = aim - area.get_center()
	if direction.length_squared() < 1.0:
		return PackedVector2Array()
	var edge: Vector2 = ComicInk.superellipse_edge(area, direction)
	var length: float = area.get_center().distance_to(aim) - area.get_center().distance_to(edge)
	if length < 6.0:
		return PackedVector2Array()
	var unit: Vector2 = direction.normalized()
	var side: Vector2 = unit.orthogonal() * minf(half_width, minf(area.size.x, area.size.y) * 0.25)
	# Start a little inside the body, so the wedge and the body join.
	var base: Vector2 = edge - unit * 6.0
	return PackedVector2Array([base + side, edge + unit * minf(length, max_length), base - side])


# How far the shape reaches past its body, in reference pixels.
func _depth() -> float:
	if balloon_style == ComicBalloonSlot.BalloonStyle.SHOUT:
		return SPIKE_DEPTH
	if balloon_style == ComicBalloonSlot.BalloonStyle.THOUGHT:
		return BUMP_DEPTH
	return 0.0


func _draw() -> void:
	if _font == null or outline.is_empty():
		return
	var narration: bool = balloon_style == ComicBalloonSlot.BalloonStyle.NARRATION
	var thought: bool = balloon_style == ComicBalloonSlot.BalloonStyle.THOUGHT
	var fill: Color = NARRATION_PAPER if narration else PAPER
	var width: float = OUTLINE * _scale
	# Both outlines first at twice the width, then both fills: the fills cover
	# the inner halves and body and tail read as one shape.
	_stroke(outline, width * 2.0)
	if not tail.is_empty() and not thought:
		_stroke(tail, width * 2.0)
	draw_colored_polygon(outline, fill)
	if not tail.is_empty():
		if thought:
			_draw_thought_dots(fill, width)
		else:
			draw_colored_polygon(tail, fill)
	var position_px: Vector2 = Vector2(body.get_center().x - fitted.wrap_width * 0.5, text_rect.position.y + _font.get_ascent(fitted.font_size))
	draw_multiline_string(_font, position_px, words, HORIZONTAL_ALIGNMENT_CENTER, fitted.wrap_width, fitted.font_size, -1, INK, ComicTextFit.BREAK_FLAGS)
	if speaker != "":
		_draw_speaker()


func _stroke(points: PackedVector2Array, width: float) -> void:
	var closed: PackedVector2Array = points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, INK, width, true)


# A thought's tail is three shrinking bubbles.
func _draw_thought_dots(fill: Color, width: float) -> void:
	var from: Vector2 = (tail[0] + tail[2]) * 0.5
	var to: Vector2 = tail[1]
	for i: int in 3:
		var at: Vector2 = from.lerp(to, 0.35 + 0.3 * float(i))
		var radius: float = (9.0 - 2.5 * float(i)) * _scale
		draw_circle(at, radius + width, INK)
		draw_circle(at, radius, fill)


# The speaker's name tag over the body's top edge (zero when there is no name).
func speaker_tag_size() -> Vector2:
	if speaker == "" or _font == null or fitted == null:
		return Vector2.ZERO
	var name_size: Vector2 = _font.get_string_size(speaker, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _speaker_font_size())
	return name_size + Vector2(12.0, 2.0) * _scale


func _speaker_font_size() -> int:
	return maxi(int(round(float(fitted.font_size) * 0.75)), 10)


func _draw_speaker() -> void:
	var size_px: int = _speaker_font_size()
	var tag_size: Vector2 = speaker_tag_size()
	var tag: Rect2 = Rect2(Vector2(body.position.x + 8.0 * _scale, body.position.y - (tag_size.y - 2.0 * _scale)), tag_size)
	draw_rect(tag, INK)
	draw_string(_font, tag.position + Vector2(6.0 * _scale, 1.0 * _scale + _font.get_ascent(size_px)), speaker, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size_px, SPEAKER_TEXT)
