class_name WaitGoal
extends Goal
# Holds position for a time while turning to watch the target.

var duration: float


func _init(seconds: float = 0.5) -> void:
	duration = seconds
	timeout = seconds + 1.0


func goal_name() -> StringName:
	return &"wait"


func update(context: GoalContext) -> Status:
	if elapsed >= duration - EPSILON:
		return Status.SUCCESS
	_face_target(context)
	return Status.RUNNING
