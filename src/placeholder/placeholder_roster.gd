class_name PlaceholderRoster
extends RefCounted
# Thirty placeholder boss stubs for a whole run (S5.10): the five placeholder
# bodies of S3.10 six times each, with their own name, two motif tags, pacing
# tier, colour and stats. Built in code (D-25). A boss definition is built when
# asked for, so a run only builds the one it is about to fight.
#
# Stub number n (0-29):
#   body     n % 5: duelist, giant, sisters, colossus, crawler
#   variant  n / 5: which of the six colours and walking speeds
#   tier     (n / 5) % 3: 0 early, 2 late (D-53 pacing), so each tier has two of
#            each body
#   tags     two motifs; no two stubs share the same pair, so the clue a
#            next-boss choice shows (both tags) names one stub
# The move sets are the body's own. Numbers are provisional, like the five
# bosses they copy.

const COUNT: int = 30
const BODY_COUNT: int = 5
const TIER_COUNT: int = 3
const BODY_NAMES := ["fencer", "hulk", "sisters", "colossus", "crawler"]
const MOTIFS := ["blade", "stone", "veil", "ash", "salt", "bell", "mirror", "rope", "moth", "candle", "bone", "water"]
# Max HP and posture per tier, on top of the body's own.
const TIER_HP := [0.85, 1.0, 1.15]
const TIER_POSTURE := [0.9, 1.0, 1.1]
# Walking and strafing speed per variant.
const VARIANT_SPEED := [1.0, 0.92, 1.08, 0.96, 1.04, 1.0]
# Muted tints, all lighter or warmer than the player's slate blue (S3.F3d).
const VARIANT_TINTS := [
	Color(0.8, 0.76, 0.68),
	Color(0.66, 0.36, 0.26),
	Color(0.48, 0.58, 0.36),
	Color(0.78, 0.6, 0.24),
	Color(0.55, 0.34, 0.54),
	Color(0.74, 0.5, 0.5),
]


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for n: int in COUNT:
		out.append(id_at(n))
	return out


static func id_at(n: int) -> StringName:
	return StringName("stub_%02d" % (n + 1))


# The stub's number, or -1 for an id that is not one of the stubs.
static func index_of(id: StringName) -> int:
	for n: int in COUNT:
		if id_at(n) == id:
			return n
	return -1


static func has(id: StringName) -> bool:
	return index_of(id) >= 0


static func body_of(id: StringName) -> int:
	return maxi(index_of(id), 0) % BODY_COUNT


static func variant_of(id: StringName) -> int:
	return floori(float(maxi(index_of(id), 0)) / float(BODY_COUNT))


static func tier_of(id: StringName) -> int:
	return variant_of(id) % TIER_COUNT


static func tint_of(id: StringName) -> Color:
	return VARIANT_TINTS[variant_of(id)]


static func name_key(id: StringName) -> String:
	return "BOSS_%s" % String(id).to_upper()


# Neighbouring motifs for the first twelve stubs, then motifs five apart, then
# three apart: three distances, so no pair repeats.
static func tags_of(id: StringName) -> PackedStringArray:
	var n: int = maxi(index_of(id), 0)
	var step: int = 1
	if n >= 24:
		step = 3
	elif n >= 12:
		step = 5
	var first: String = MOTIFS[n % MOTIFS.size()]
	var second: String = MOTIFS[(n + step) % MOTIFS.size()]
	return PackedStringArray([first, second])


static func ids_of_body(body: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for n: int in COUNT:
		if n % BODY_COUNT == body:
			out.append(id_at(n))
	return out


# A new definition for the stub, or null for an unknown id.
static func boss(id: StringName) -> BossDefinition:
	if not has(id):
		return null
	var out: BossDefinition = null
	match body_of(id):
		0:
			out = PlaceholderBosses.duelist()
		1:
			out = PlaceholderBosses.giant()
		2:
			out = PlaceholderBosses.sister()
		3:
			out = PlaceholderBosses.colossus()
		_:
			out = PlaceholderBosses.crawler()
	out.boss_id = id
	out.display_name_key = name_key(id)
	out.tags = tags_of(id)
	out.stats.max_hp = roundf(out.stats.max_hp * float(TIER_HP[tier_of(id)]))
	out.stats.posture.max_posture = roundf(out.stats.posture.max_posture * float(TIER_POSTURE[tier_of(id)]))
	var speed: float = VARIANT_SPEED[variant_of(id)]
	out.walk_speed *= speed
	out.strafe_speed *= speed
	return out


# The body's encounter with this stub in every boss seat. Its id is the stub's,
# so the fight's seed is the one RunSession.encounter_seed() gives.
static func encounter(id: StringName) -> EncounterDefinition:
	if not has(id):
		return null
	var out: EncounterDefinition = null
	match body_of(id):
		0:
			out = PlaceholderBosses.duelist_encounter()
		1:
			out = PlaceholderBosses.giant_encounter()
		2:
			out = PlaceholderBosses.trio_encounter()
		3:
			out = PlaceholderBosses.colossus_encounter()
		_:
			out = PlaceholderBosses.crawler_encounter()
	out.encounter_id = id
	for actor: EncounterActorDef in out.actors:
		actor.boss_id = id
	return out


# Tells the story about every stub: tags for bridges, names for text, tiers
# for pacing. It needs no move sets, so the definitions it passes are bare.
static func register(world: WorldState, director: TransitionDirector) -> void:
	for id: StringName in ids():
		var bare: BossDefinition = BossDefinition.new()
		bare.boss_id = id
		bare.display_name_key = name_key(id)
		bare.tags = tags_of(id)
		director.register_boss(world, bare, tier_of(id))
