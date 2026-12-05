class_name ShakeOffGoal
extends Goal
# Throws off a climbing player (D-30) with a shake move. Succeeds once the
# player is off; fails when every attempt is used and the player still holds
# on. The boss does not turn: the player is on its body.

var action: ActionDefinition
var max_attempts: int
var attempts: int = 0


func _init(shake: ActionDefinition = null, tries: int = 1) -> void:
	action = shake
	max_attempts = maxi(tries, 1)
	var length: float = shake.total_duration + shake.whiff_recovery_add + shake.block_recovery_add if shake != null else 0.0
	timeout = length * max_attempts + 2.0


func goal_name() -> StringName:
	return &"shake_off"


func update(context: GoalContext) -> Status:
	var busy: bool = context.fighter.combatant.executor.is_running()
	if busy:
		# Let a running move finish, even when the player has already let go.
		return Status.RUNNING
	if not context.player_climbing:
		return Status.SUCCESS
	if action == null or attempts >= max_attempts:
		return Status.FAIL
	if not _begin_action(context, action):
		return Status.FAIL
	# The player is on the body: nothing to warp toward.
	context.fighter.warp_target_id = NO_WARP_TARGET
	attempts += 1
	return Status.RUNNING
