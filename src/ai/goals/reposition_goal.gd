class_name RepositionGoal
extends Goal
# Backs away, facing the target, until it is at least `distance` metres off.
# Cornered, the boss fails by timeout and chooses again.

var distance: float


func _init(wanted_distance: float = 5.0, time_limit: float = 3.0) -> void:
	distance = wanted_distance
	timeout = time_limit


func goal_name() -> StringName:
	return &"reposition"


func update(context: GoalContext) -> Status:
	if not context.has_target():
		return Status.FAIL
	var fighter: SimFighter = context.fighter
	_face_target(context)
	if fighter.distance_to(context.target) >= distance - EPSILON:
		return Status.SUCCESS
	fighter.velocity = -fighter.direction_to(context.target) * context.walk_speed
	return Status.RUNNING
