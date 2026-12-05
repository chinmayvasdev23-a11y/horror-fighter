class_name GoalContext
extends RefCounted
# What the goals know about the fight (technical design §6.2). The boss brain
# (S3.5) builds one in each think() and passes it to GoalStack.tick(). Do not
# keep it in the brain: the fighter owns its brain, so a stored context would
# be a RefCounted cycle and leak. The facts about the player hold only what
# the fairness gates (S3.4) let the boss see: a device the boss does not know
# about is not here.

var fighter: SimFighter
# The player. Goals that need a target fail when it is null or dead.
var target: SimFighter = null

# Movement speeds in m/s.
var walk_speed: float = 2.0
var strafe_speed: float = 1.5
var hover_speed: float = 2.0
# Height of the floor under the boss; HoverGoal measures from it.
var floor_height: float = 0.0

var player_climbing: bool = false
# The device the player is using (empty = none) and where it is.
var device_id: StringName = &""
var device_position: Vector3 = Vector3.ZERO


func _init(self_fighter: SimFighter = null, target_fighter: SimFighter = null) -> void:
	fighter = self_fighter
	target = target_fighter


func has_target() -> bool:
	return target != null and not target.combatant.is_dead()
