class_name ContestDeviceGoal
extends Goal
# Stops the player using an arena device (D-31): walks within reach of the
# player at the device, or of the device itself, turns to it and performs one
# move. Succeeds after that move, or at once when the player has let go before
# it started. The brain decides when contesting is fair (S3.4) and which move;
# damage to devices comes with S3.15.

enum Aim { PLAYER, DEVICE }

# The move starts once the boss faces the point within this angle.
const FACING_TOLERANCE_DEG: float = 15.0

var device_id: StringName
var action: ActionDefinition
var aim: Aim
# Horizontal distance from which the move is performed.
var reach: float
var performed: bool = false


func _init(contested_device: StringName = &"", move: ActionDefinition = null, move_reach: float = 2.4, aim_at: Aim = Aim.PLAYER, time_limit: float = 8.0) -> void:
	device_id = contested_device
	action = move
	reach = move_reach
	aim = aim_at
	timeout = time_limit


func goal_name() -> StringName:
	return &"contest_device"


func update(context: GoalContext) -> Status:
	var fighter: SimFighter = context.fighter
	var busy: bool = fighter.combatant.executor.is_running()
	if performed:
		return Status.RUNNING if busy else Status.SUCCESS
	if device_id == &"" or context.device_id != device_id:
		return Status.SUCCESS
	if action == null or (aim == Aim.PLAYER and not context.has_target()):
		return Status.FAIL
	var point: Vector3 = context.target.position() if aim == Aim.PLAYER else context.device_position
	var to_point: Vector3 = point - fighter.position()
	to_point.y = 0.0
	var direction: Vector3 = to_point.normalized() if to_point.length_squared() > 0.000001 else fighter.forward()
	fighter.desired_facing = direction
	if to_point.length() > reach + EPSILON:
		if not busy:
			fighter.velocity = direction * context.walk_speed
		return Status.RUNNING
	if busy or fighter.forward().angle_to(direction) > deg_to_rad(FACING_TOLERANCE_DEG):
		return Status.RUNNING
	if not _begin_action(context, action):
		return Status.FAIL
	if aim == Aim.DEVICE:
		fighter.warp_target_id = NO_WARP_TARGET
	performed = true
	return Status.RUNNING
