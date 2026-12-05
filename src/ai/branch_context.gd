class_name BranchContext
extends RefCounted
# What the branch evaluator knows about the fight when the running move reaches
# a branch marker (technical design §6.2). The boss brain (S3.5) builds one at
# each marker with fresh values; BranchEvaluator only reads it. As with
# MoveContext, the facts about the player hold only what the fairness gates
# (S3.4) let the boss see, and a device the boss does not know about is not in
# device_states.

# The player's dodge, as the player sees it while facing the boss: BACK is away
# from the boss, FORWARD toward it, LEFT and RIGHT are the player's own sides
# (the boss's opposite sides). NONE = no dodge to react to.
enum Dodge { NONE, FORWARD, BACK, LEFT, RIGHT }

# A dodge this close to straight away from the boss counts as BACK, and this
# close to straight toward it as FORWARD; anything between is a side dodge.
const STRAIGHT_ARC_DEG: float = 45.0

# Horizontal distance from the boss to the player, in metres.
var distance: float = 0.0
# Angle between the boss's forward direction and the direction to the player,
# in degrees: 0 = dead ahead, 180 = behind. The sign is ignored.
var angle_deg: float = 0.0
# The dodge the player made during the running move; see dodge_from().
var player_dodge: Dodge = Dodge.NONE
# What the player is exposed by (heal, cast, device, climb_rest), or empty.
var vulnerability_tag: StringName = &""
var player_guarding: bool = false
var player_airborne: bool = false
var player_climbing: bool = false
# Current state of each device the boss knows about: device_id -> state.
var device_states: Dictionary = {}
# This boss's broken parts, by part_id.
var broken_parts: Array[StringName] = []
# Actors of this encounter that are down, by actor_key.
var downed_actors: Array[StringName] = []


static func dodge_from(direction: Vector3, player_position: Vector3, boss_position: Vector3) -> Dodge:
	# Names a dodge from its world direction (SimFighter.action_direction).
	# Height is ignored: signed_angle_to() measures the full 3D angle, so both
	# vectors are flattened first (godotengine/godot#83650).
	var away: Vector3 = player_position - boss_position
	away.y = 0.0
	var flat: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if away.length_squared() < 0.000001 or flat.length_squared() < 0.000001:
		return Dodge.NONE
	# Seen from "away", a negative turn about up is the facing player's left.
	var turn: float = rad_to_deg(away.signed_angle_to(flat, Vector3.UP))
	if absf(turn) <= STRAIGHT_ARC_DEG:
		return Dodge.BACK
	if absf(turn) >= 180.0 - STRAIGHT_ARC_DEG:
		return Dodge.FORWARD
	return Dodge.LEFT if turn < 0.0 else Dodge.RIGHT
