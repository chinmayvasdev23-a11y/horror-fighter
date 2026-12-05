class_name AttackGoal
extends Goal
# Performs one move and ends when the body is free again, so a follow-up the
# brain chains at a branch marker still counts as this attack. Waits while
# another action runs; fails when the move cannot be paid for. It does not
# walk into range: push an ApproachGoal first.

# Covers the wait for the body, the move and its chained follow-ups.
const DEFAULT_TIMEOUT: float = 8.0

var action: ActionDefinition
# True once the move has started (the brain starts its cooldown then).
var performed: bool = false


func _init(move: ActionDefinition = null) -> void:
	action = move
	var length: float = move.total_duration + move.whiff_recovery_add + move.block_recovery_add if move != null else 0.0
	timeout = maxf(DEFAULT_TIMEOUT, length + 2.0)


func goal_name() -> StringName:
	return &"attack"


func update(context: GoalContext) -> Status:
	var busy: bool = context.fighter.combatant.executor.is_running()
	if performed:
		_face_target(context)
		return Status.RUNNING if busy else Status.SUCCESS
	if action == null or not context.has_target():
		return Status.FAIL
	_face_target(context)
	if busy:
		return Status.RUNNING
	if not _begin_action(context, action):
		return Status.FAIL
	performed = true
	return Status.RUNNING
