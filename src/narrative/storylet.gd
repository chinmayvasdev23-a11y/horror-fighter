class_name Storylet
extends Resource
# A piece of story that can be shown when its requirements hold (technical
# design §11.2, D-50). `StoryletSelector` picks one from a pool:
#
#   kind          what slot of a transition it fills (RESOLUTION after a fight,
#                 BRIDGE between two bosses, INTRO before a fight, INTERSTITIAL
#                 anywhere, ENDING at the end of a run);
#   applies to    `boss_ids` for every kind but BRIDGE (empty = any boss), the
#                 pair `from_boss` -> `to_boss` for BRIDGE (an empty side = any);
#   requirements  predicates that must all be true;
#   priority      a hard tier: an eligible storylet of higher priority always
#                 wins over one of lower priority;
#   salience      within a tier, the more salient wins; -1 (the default) means
#                 the number of requirement predicates (`Predicate.complexity`),
#                 so a more specific storylet beats a general one;
#   repeat        ONCE_EVER (never again once seen, kept in the codex),
#                 ONCE_PER_RUN (default), ALWAYS;
#   sequence      what is shown;
#   effects       changes to the story state once it has been shown.
#
# Choices are steps of the sequence (ChoiceStep, S5.5); next-boss choices are
# the transition director's (S5.4).

enum Kind { RESOLUTION, BRIDGE, INTRO, INTERSTITIAL, ENDING }
enum Repeat { ONCE_EVER, ONCE_PER_RUN, ALWAYS }

# Prefix of the codex entry (and run flag) that records a storylet as seen.
const SEEN_PREFIX: String = "storylet:"
const AUTO_SALIENCE: int = -1

@export var id: StringName = &""
@export var kind: Kind = Kind.INTERSTITIAL
@export var boss_ids: Array[StringName] = []
@export var from_boss: StringName = &""
@export var to_boss: StringName = &""
@export var requirements: Array[Predicate] = []
@export var salience: int = AUTO_SALIENCE
@export var priority: int = 0
@export var repeat: Repeat = Repeat.ONCE_PER_RUN
@export var sequence: CinematicSequence = null
@export var effects: Array[StoryletEffect] = []


# The codex entry and run flag that mark this storylet as seen.
func seen_key() -> StringName:
	return StringName(SEEN_PREFIX + String(id))


# Whether the storylet is about `boss` (for BRIDGE: the pair `boss` -> `other`).
func applies_to(boss: StringName, other: StringName = &"") -> bool:
	if kind == Kind.BRIDGE:
		return (from_boss == &"" or from_boss == boss) and (to_boss == &"" or to_boss == other)
	return boss_ids.is_empty() or boss_ids.has(boss)


# How many bosses the storylet names for its slot (0 = any boss). Between two
# storylets of equal priority and salience the one written for these bosses
# wins over a general one.
func specificity() -> int:
	if kind == Kind.BRIDGE:
		return (1 if from_boss != &"" else 0) + (1 if to_boss != &"" else 0)
	return 0 if boss_ids.is_empty() else 1


func effective_salience() -> int:
	if salience != AUTO_SALIENCE:
		return salience
	var total: int = 0
	for requirement: Predicate in requirements:
		if requirement != null:
			total += requirement.complexity()
	return total


# False once the repeat policy forbids showing it again.
func can_repeat(world: WorldState) -> bool:
	if world == null:
		return false
	match repeat:
		Repeat.ONCE_EVER:
			return not world.codex_seen(seen_key())
		Repeat.ONCE_PER_RUN:
			return not world.run_vars.has(seen_key())
	return true


func requirements_met(world: WorldState) -> bool:
	if world == null:
		return false
	for requirement: Predicate in requirements:
		if requirement == null or not requirement.evaluate(world):
			return false
	return true


# Eligible now: about these bosses, allowed to repeat, every requirement true.
func is_eligible(world: WorldState, boss: StringName, other: StringName = &"") -> bool:
	return applies_to(boss, other) and can_repeat(world) and requirements_met(world)


# Records the storylet as seen (codex and this run) and applies its effects in
# order. The caller does this once the sequence has played.
func mark_shown(world: WorldState) -> void:
	if world == null:
		return
	world.mark_codex_seen(seen_key())
	world.set_flag(seen_key())
	for effect: StoryletEffect in effects:
		if effect != null:
			effect.apply(world)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var label: String = "storylet %s" % id
	if id == &"" or (SEEN_PREFIX + String(id)).length() > WorldState.MAX_NAME_LENGTH:
		errors.append("%s needs an id of 1 to %d characters" % [label, WorldState.MAX_NAME_LENGTH - SEEN_PREFIX.length()])
	if kind == Kind.BRIDGE:
		if not boss_ids.is_empty():
			errors.append("%s is a bridge: name its bosses in from_boss and to_boss, not boss_ids" % label)
		if from_boss != &"" and from_boss == to_boss:
			errors.append("%s bridges %s to itself" % [label, from_boss])
	elif from_boss != &"" or to_boss != &"":
		errors.append("%s is not a bridge: name its bosses in boss_ids" % label)
	for boss: StringName in boss_ids:
		if boss == &"":
			errors.append("%s has an empty boss id" % label)
	if salience < AUTO_SALIENCE:
		errors.append("%s has salience %d (use -1 for automatic, or 0 and up)" % [label, salience])
	for requirement: Predicate in requirements:
		if requirement == null:
			errors.append("%s has an empty requirement" % label)
			continue
		for problem: String in requirement.validate():
			errors.append("%s requirement: %s" % [label, problem])
	for effect: StoryletEffect in effects:
		if effect == null:
			errors.append("%s has an empty effect" % label)
			continue
		for problem: String in effect.validate():
			errors.append("%s effect: %s" % [label, problem])
	if sequence == null:
		errors.append("%s has no sequence" % label)
	else:
		for problem: String in sequence.validate():
			errors.append("%s sequence: %s" % [label, problem])
	return errors
