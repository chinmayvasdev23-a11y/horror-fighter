class_name ApproachGoal
extends Goal
# Walks until the target is within the distance band [min, max] (horizontal,
# metres), backing off when it is closer than the band. Straight-line: a
# blocked path ends in the timeout.

var min_distance: float
var max_distance: float


func _init(band_min: float = 0.0, band_max: float = 3.0, time_limit: float = 4.0) -> void:
	min_distance = band_min
	max_distance = maxf(band_max, band_min)
	timeout = time_limit


func goal_name() -> StringName:
	return &"approach"


func update(context: GoalContext) -> Status:
	if not context.has_target():
		return Status.FAIL
	var fighter: SimFighter = context.fighter
	var distance: float = fighter.distance_to(context.target)
	_face_target(context)
	if distance > max_distance + EPSILON:
		fighter.velocity = fighter.direction_to(context.target) * context.walk_speed
		return Status.RUNNING
	if distance < min_distance - EPSILON:
		fighter.velocity = -fighter.direction_to(context.target) * context.walk_speed
		return Status.RUNNING
	return Status.SUCCESS
