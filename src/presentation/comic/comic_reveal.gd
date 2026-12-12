class_name ComicReveal
extends RefCounted
# Reveal transitions of a comic panel (S5.6, technical design §11.4): where a
# panel is and how it looks `t` of the way (0 to 1) through its reveal.
# Pure maths, so it is tested without a scene.
#   fade       appears in place
#   slide      comes in from the right
#   page_turn  unfolds from its left edge, shaded while it is edge-on
#   bleed      breaks its frame and grows to fill the whole page

const FADE: StringName = &"fade"
const SLIDE: StringName = &"slide"
const PAGE_TURN: StringName = &"page_turn"
const BLEED: StringName = &"bleed"
const TRANSITIONS := [&"fade", &"slide", &"page_turn", &"bleed"]
# Seconds.
const DURATIONS := {&"fade": 0.35, &"slide": 0.4, &"page_turn": 0.6, &"bleed": 0.5}
# A slide starts this share of the page width to the right.
const SLIDE_SHARE: float = 0.12
const TURN_SHADE: float = 0.6

var rect: Rect2 = Rect2()
var alpha: float = 1.0
# Horizontal squash about the left edge (1 = flat on the page).
var turn: float = 1.0
# Darkening, 0 to 1.
var shade: float = 0.0
# 1 = the frame is drawn in full, 0 = no frame.
var frame_alpha: float = 1.0


# `transition` if it is known, else fade.
static func resolved(transition: StringName) -> StringName:
	return transition if TRANSITIONS.has(transition) else FADE


static func duration(transition: StringName) -> float:
	var seconds: float = DURATIONS[ComicReveal.resolved(transition)]
	return seconds


static func sample(transition: StringName, t: float, panel_rect: Rect2, page_rect: Rect2) -> ComicReveal:
	var out: ComicReveal = ComicReveal.new()
	out.rect = panel_rect
	var k: float = smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))
	match ComicReveal.resolved(transition):
		SLIDE:
			out.alpha = k
			out.rect.position.x += page_rect.size.x * SLIDE_SHARE * (1.0 - k)
		PAGE_TURN:
			out.turn = k
			out.shade = TURN_SHADE * (1.0 - k)
		BLEED:
			out.alpha = clampf(k * 3.0, 0.0, 1.0)
			out.rect = Rect2(panel_rect.position.lerp(page_rect.position, k), panel_rect.size.lerp(page_rect.size, k))
			out.frame_alpha = 1.0 - k
		_:
			out.alpha = k
	return out
