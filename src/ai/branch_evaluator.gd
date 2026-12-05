class_name BranchEvaluator
extends RefCounted
# OnIf branches (D-17, technical design §6.2). Pure: it reads BranchRules and a
# BranchContext and keeps no state. At each branch marker of the running move
# the boss brain (S3.5) calls choose() and, when it gets a rule back, chains
# into rule.next_action.

# PLAYER_BEHIND: the player is at least this far round from the boss's forward
# direction. Provisional; the balance simulator (S3.11) is where it gets tuned.
const BEHIND_ANGLE_DEG: float = 120.0
# The vulnerability_tag a healing player publishes (S3.4).
const TAG_HEAL: StringName = &"heal"

# Positions and angles computed in floats can miss a band edge by a hair.
const _EPSILON: float = 0.0001


static func matches(rule: BranchRule, context: BranchContext) -> bool:
	# Whether the rule's condition holds. Marker and probability are choose()'s.
	if rule == null:
		return false
	match rule.condition:
		BranchRule.Condition.ALWAYS:
			return true
		BranchRule.Condition.DISTANCE_BAND:
			return _within(context.distance, rule)
		BranchRule.Condition.ANGLE_OVER:
			return _within(_off_forward(context.angle_deg), rule)
		BranchRule.Condition.PLAYER_DODGED_LEFT:
			return context.player_dodge == BranchContext.Dodge.LEFT
		BranchRule.Condition.PLAYER_DODGED_RIGHT:
			return context.player_dodge == BranchContext.Dodge.RIGHT
		BranchRule.Condition.PLAYER_DODGED_BACK:
			return context.player_dodge == BranchContext.Dodge.BACK
		BranchRule.Condition.PLAYER_HEALING:
			return context.vulnerability_tag == TAG_HEAL
		BranchRule.Condition.PLAYER_GUARDING:
			return context.player_guarding
		BranchRule.Condition.PLAYER_AIRBORNE:
			return context.player_airborne
		BranchRule.Condition.PLAYER_BEHIND:
			return _off_forward(context.angle_deg) >= BEHIND_ANGLE_DEG - _EPSILON
		BranchRule.Condition.DEVICE_STATE:
			if not context.device_states.has(rule.device_id):
				return false
			var state: StringName = context.device_states[rule.device_id]
			return state == rule.device_state
		BranchRule.Condition.PART_BROKEN:
			return context.broken_parts.has(rule.part_id)
		BranchRule.Condition.ACTOR_DOWN:
			return context.downed_actors.has(rule.actor_key)
		BranchRule.Condition.PLAYER_CLIMBING:
			return context.player_climbing
	return false


static func choose(rules: Array[BranchRule], marker_index: int, context: BranchContext, rng: DeterministicRng) -> BranchRule:
	# Rules are tried in the order they are written: each one for this marker
	# whose condition holds gets one roll of its probability, and the first
	# success wins. Returns null when none does. Only a probability strictly
	# between 0 and 1 draws from rng, so a replayed attempt branches the same.
	for rule: BranchRule in rules:
		if rule == null or rule.next_action == null or rule.marker_index != marker_index:
			continue
		if matches(rule, context) and rng.chance(rule.probability):
			return rule
	return null


static func _within(value: float, rule: BranchRule) -> bool:
	return value >= rule.min_value - _EPSILON and value <= rule.max_value + _EPSILON


static func _off_forward(angle_deg: float) -> float:
	# Degrees away from dead ahead, 0-180, whichever side.
	return absf(wrapf(angle_deg, -180.0, 180.0))
