class_name ClimbIntent
extends RefCounted
# One step of climbing input and state shared between a climber's brain and
# the ClimbCoordinator (S3.13b). The brain fills the requests from its input
# each think(); the coordinator answers with `climbing` and `resting` after the
# combat step. Kept as plain data so the brain needs no climbing rules.

# Requests, written by the brain, cleared by the coordinator after use.
var grab: bool = false
var jump: bool = false
# The stick in the zone's plane: x sideways, y up (stick forward climbs).
var move: Vector2 = Vector2.ZERO

# State, written by the coordinator.
var climbing: bool = false
var resting: bool = false
var grip_fraction: float = 1.0


func clear_requests() -> void:
	grab = false
	jump = false
