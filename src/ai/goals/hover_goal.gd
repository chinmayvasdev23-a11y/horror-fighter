class_name HoverGoal
extends Goal
# Keeps a floating boss (D-34) in a height band above the floor: rises or
# sinks into it, then succeeds after `hold` seconds inside it (0 = on
# arrival). Marks the fighter as hovering, which switches gravity off for it;
# it stays that way after the goal ends, at the height it reached.

var min_height: float
var max_height: float
var hold: float
var held: float = 0.0
var _was_inside: bool = false


func _init(band_min: float = 1.0, band_max: float = 2.0, hold_seconds: float = 0.0, time_limit: float = 4.0) -> void:
	min_height = band_min
	max_height = maxf(band_max, band_min)
	hold = hold_seconds
	timeout = maxf(time_limit, hold_seconds + 2.0)


func goal_name() -> StringName:
	return &"hover"


func update(context: GoalContext) -> Status:
	var fighter: SimFighter = context.fighter
	fighter.hovering = true
	_face_target(context)
	var height: float = fighter.position().y - context.floor_height
	if height < min_height - EPSILON:
		fighter.vertical_velocity = context.hover_speed
		_was_inside = false
		return Status.RUNNING
	if height > max_height + EPSILON:
		fighter.vertical_velocity = -context.hover_speed
		_was_inside = false
		return Status.RUNNING
	# Inside the band: stop climbing, or the speed carries the body on
	# through the next goals.
	fighter.vertical_velocity = 0.0
	if _was_inside:
		held += fighter.scaled_dt
	_was_inside = true
	return Status.SUCCESS if held >= hold - EPSILON else Status.RUNNING
