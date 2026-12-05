class_name Goal
extends RefCounted
# One tactic of a boss (D-17, technical design §6.2). A GoalStack calls
# update() once per simulation step on the goal on top. update() sets the
# fighter's velocity, facing and actions and returns the goal's status.
#
# A goal is used once. `elapsed` is the time it has spent on top of the
# stack, on the fighter's own clock (it does not run during hit-stop and runs
# slowly in slow motion). A goal still RUNNING at `timeout` fails, so a boss
# can never stay stuck. Goals hold no reference to the stack: that would be a
# RefCounted cycle.

enum Status { RUNNING, SUCCESS, FAIL }

# Times counted in 1/60 s steps can fall a hair short of a round number.
const EPSILON: float = 0.0001
# A warp_target_id no fighter has: motion warping stays off. (An empty id
# would warp toward the nearest enemy.)
const NO_WARP_TARGET: StringName = &"no_warp_target"

var timeout: float = 4.0
var elapsed: float = 0.0
# Set by the stack on the first update.
var started: bool = false


# Short name for logs and the debug readout.
func goal_name() -> StringName:
	return &"goal"


func update(_context: GoalContext) -> Status:
	return Status.SUCCESS


# Turns toward the target; how fast is the fighter's turn speed or, during an
# action, the action's rotation tracks.
func _face_target(context: GoalContext) -> void:
	if context.has_target():
		context.fighter.desired_facing = context.fighter.direction_to(context.target)


# Starts an action from the current facing: there is no snap turn, tracking
# comes from the action's rotation and warp windows (D-12). False when the
# fighter lacks the stamina or meter for it.
func _begin_action(context: GoalContext, action: ActionDefinition) -> bool:
	var fighter: SimFighter = context.fighter
	if not fighter.combatant.start_action(action):
		return false
	fighter.warp_target_id = context.target.id if context.has_target() else &""
	fighter.action_direction = fighter.forward()
	return true
