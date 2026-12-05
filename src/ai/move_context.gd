class_name MoveContext
extends RefCounted
# What the move scorer knows about the fight at the moment a boss picks a move
# (technical design §6.2). The boss brain (S3.5) fills it in; MoveScorer only
# reads it. The scorer does not judge fairness: vulnerability_tag and the other
# facts about the player hold only what the fairness gates (S3.4) let the boss
# see.

# Horizontal distance from the boss to the player, in metres.
var distance: float = 0.0
# Angle between the boss's forward direction and the direction to the player,
# in degrees: 0 = dead ahead, 180 = behind. The sign is ignored.
var angle_deg: float = 0.0
# Moveset tier of this run, 0-3.
var tier: int = 0
# Seconds of cooldown left, keyed by action_id. A missing id is ready.
var cooldowns: Dictionary = {}
# The last move the boss used, and how many times in a row it has used it.
var last_action_id: StringName = &""
var repeat_count: int = 0
# What the player is exposed by (heal, cast, device, climb_rest), or empty.
var vulnerability_tag: StringName = &""
# Situations that some moves are made for (D-30, D-31).
var player_climbing: bool = false
var player_overhead: bool = false
var player_using_device: bool = false
# Beyond this distance the player counts as "at range": gap closers are boosted.
var long_range: float = 3.5


func cooldown_left(action_id: StringName) -> float:
	var left: float = cooldowns.get(action_id, 0.0)
	return left
