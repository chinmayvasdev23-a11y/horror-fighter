class_name TelegraphHighlight
extends RefCounted
# One telegraph highlight on the overlay (S4.6, D-22, D-33): a ring that closes
# on the attacker's anchor point while the telegraph is open, ending at the
# first active frame, then fades out. Pure logic; TelegraphOverlay draws it.
# Smooth by design: alpha only rises and falls, never flickers, so a highlight
# is never a flash. It reads the cue and never changes timing (D-12).

const START_RADIUS: float = 96.0
const END_RADIUS: float = 34.0
const FADE_OUT: float = 0.2
# The comfort option comfort/flash_reduction caps the brightness (GlowDriver uses the same cap).
const REDUCED_CAP: float = 0.5

var key: StringName = &""
var danger: TelegraphCue.Danger = TelegraphCue.Danger.NORMAL
var lead_time: float = 0.45
var elapsed: float = 0.0
var point: Vector2 = Vector2.ZERO


# Seconds of rise before the first active frame (0 to 1 of the lead time).
func progress() -> float:
	return clampf(elapsed / maxf(lead_time, 0.01), 0.0, 1.0)


func is_finished() -> bool:
	return elapsed >= lead_time + FADE_OUT


# The ring radius in pixels: wide at the start, closing as the hit nears.
func radius() -> float:
	var t: float = progress()
	return lerpf(START_RADIUS, END_RADIUS, t * t)


func alpha(reduced: bool = false) -> float:
	var value: float
	if elapsed < lead_time:
		value = progress()
	else:
		value = clampf(1.0 - (elapsed - lead_time) / FADE_OUT, 0.0, 1.0)
	if reduced:
		value = minf(value, REDUCED_CAP)
	return value


func color() -> Color:
	match danger:
		TelegraphCue.Danger.HEAVY:
			return Color(1.0, 0.62, 0.22)
		TelegraphCue.Danger.PERILOUS:
			return Color(1.0, 0.3, 0.25)
		TelegraphCue.Danger.SPECIAL:
			return Color(0.75, 0.55, 1.0)
	return Color(1.0, 0.92, 0.72)


# How many rings a danger level draws.
func ring_count() -> int:
	return 2 if danger == TelegraphCue.Danger.HEAVY or danger == TelegraphCue.Danger.SPECIAL else 1


# The unblockable sigil (a diamond) is drawn for perilous moves.
func has_sigil() -> bool:
	return danger == TelegraphCue.Danger.PERILOUS
