class_name RecoverGoal
extends Goal
# The gap after an attack: stands still and does not turn, so the player can
# punish.

var duration: float


func _init(seconds: float = 0.8) -> void:
	duration = seconds
	timeout = seconds + 1.0


func goal_name() -> StringName:
	return &"recover"


func update(_context: GoalContext) -> Status:
	return Status.SUCCESS if elapsed >= duration - EPSILON else Status.RUNNING
