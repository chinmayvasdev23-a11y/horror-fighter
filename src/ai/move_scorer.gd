class_name MoveScorer
extends RefCounted
# The utility scorer of the boss brain (D-17, technical design §6.2). Pure: it
# reads a BossMoveEntry and a MoveContext and keeps no state.
#
#   score = weight x distance fit x angle fit x ready x recency x tier gate
#           x context
#
# pick() chooses at random, in proportion to score, among the three best moves,
# using the encounter's seeded generator so a replayed attempt chooses the same.
#
# BossMoveEntry.tags the scorer understands:
#   gap_closer   boosted when the player is beyond MoveContext.long_range
#   punish       boosted when the player is exposed (vulnerability_tag set)
#   vs_climbing, vs_overhead, vs_device
#                made for that situation: never picked outside it, boosted in
#                it. A move with several of these needs only one of them.

# A move still scores, falling linearly to 0, this far outside its band (m).
const DISTANCE_FALLOFF: float = 1.5
const REPEAT_FACTOR: float = 0.25
const TOP_COUNT: int = 3
# Provisional boosts; the balance simulator (S3.11) is where they get tuned.
const GAP_CLOSER_BOOST: float = 1.5
const PUNISH_BOOST: float = 2.0
const SITUATION_BOOST: float = 2.5

const TAG_GAP_CLOSER: String = "gap_closer"
const TAG_PUNISH: String = "punish"
const TAG_VS_CLIMBING: String = "vs_climbing"
const TAG_VS_OVERHEAD: String = "vs_overhead"
const TAG_VS_DEVICE: String = "vs_device"

# Timers counted down in 1/60 s steps can end a hair above zero.
const _EPSILON: float = 0.0001


static func score(entry: BossMoveEntry, context: MoveContext) -> float:
	# 0 means the move cannot be chosen now.
	if entry == null or entry.action == null:
		return 0.0
	if context.tier < entry.min_tier:
		return 0.0
	if context.cooldown_left(entry.action.action_id) > _EPSILON:
		return 0.0
	return (maxf(entry.weight, 0.0)
			* distance_fit(entry, context.distance)
			* angle_fit(entry, context.angle_deg)
			* recency(entry, context)
			* context_factor(entry, context))


static func distance_fit(entry: BossMoveEntry, distance: float) -> float:
	# 1 inside [min_distance, max_distance], linear to 0 outside it.
	var outside: float = maxf(maxf(entry.min_distance - distance, distance - entry.max_distance), 0.0)
	return clampf(1.0 - outside / DISTANCE_FALLOFF, 0.0, 1.0)


static func angle_fit(entry: BossMoveEntry, angle_deg: float) -> float:
	var off: float = absf(wrapf(angle_deg, -180.0, 180.0))
	return 1.0 if off <= entry.max_angle_deg + _EPSILON else 0.0


static func recency(entry: BossMoveEntry, context: MoveContext) -> float:
	# Only the move just used is held back.
	if entry.action.action_id != context.last_action_id or context.repeat_count <= 0:
		return 1.0
	if context.repeat_count >= entry.max_consecutive:
		return 0.0
	return REPEAT_FACTOR


static func context_factor(entry: BossMoveEntry, context: MoveContext) -> float:
	var factor: float = 1.0
	if entry.tags.has(TAG_GAP_CLOSER) and context.distance > context.long_range:
		factor *= GAP_CLOSER_BOOST
	if entry.tags.has(TAG_PUNISH) and context.vulnerability_tag != &"":
		factor *= PUNISH_BOOST
	var climbing: bool = entry.tags.has(TAG_VS_CLIMBING)
	var overhead: bool = entry.tags.has(TAG_VS_OVERHEAD)
	var device: bool = entry.tags.has(TAG_VS_DEVICE)
	if climbing or overhead or device:
		var applies: bool = ((climbing and context.player_climbing)
				or (overhead and context.player_overhead)
				or (device and context.player_using_device))
		factor *= SITUATION_BOOST if applies else 0.0
	return factor


static func pick(pool: Array[BossMoveEntry], context: MoveContext, rng: DeterministicRng) -> BossMoveEntry:
	# Returns null, without drawing from rng, when no move scores above 0.
	# Equal scores keep their pool order, so the result depends only on the
	# pool, the context and the generator's state.
	var best: Array[BossMoveEntry] = []
	var values: Array[float] = []
	for entry: BossMoveEntry in pool:
		var value: float = score(entry, context)
		if value <= 0.0:
			continue
		var at: int = 0
		while at < values.size() and values[at] >= value:
			at += 1
		if at >= TOP_COUNT:
			continue
		best.insert(at, entry)
		values.insert(at, value)
		if best.size() > TOP_COUNT:
			best.remove_at(TOP_COUNT)
			values.remove_at(TOP_COUNT)
	if best.is_empty():
		return null
	return best[rng.pick_weighted(PackedFloat32Array(values))]
