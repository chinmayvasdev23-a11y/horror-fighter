class_name StrafeGoal
extends Goal
# Circles the target for a time, facing it. LEFT and RIGHT are the boss's own
# sides.

enum StrafeSide { LEFT, RIGHT }

var duration: float
var side: StrafeSide


func _init(seconds: float = 1.0, to_side: StrafeSide = StrafeSide.LEFT) -> void:
	duration = seconds
	side = to_side
	timeout = seconds + 1.0


func goal_name() -> StringName:
	return &"strafe"


func update(context: GoalContext) -> Status:
	if not context.has_target():
		return Status.FAIL
	if elapsed >= duration - EPSILON:
		return Status.SUCCESS
	var fighter: SimFighter = context.fighter
	var left: Vector3 = Vector3.UP.cross(fighter.direction_to(context.target))
	fighter.velocity = left * context.strafe_speed * (1.0 if side == StrafeSide.LEFT else -1.0)
	_face_target(context)
	return Status.RUNNING
