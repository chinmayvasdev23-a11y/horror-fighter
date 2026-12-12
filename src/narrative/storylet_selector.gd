class_name StoryletSelector
extends RefCounted
# Picks the storylet to show for one slot of the story (technical design §11.2,
# D-50). Pure rules over a pool, a `WorldState` and the run's
# `DeterministicRng`, so a run replays the same story from the same seed.
#
# Order among the eligible storylets of the asked kind:
#   1. higher priority (a hard tier),
#   2. higher salience (`Storylet.effective_salience`),
#   3. higher specificity (written for these bosses rather than any boss),
#   4. a seeded random pick among the storylets still tied (pool order when
#      no generator is given).


# Every eligible storylet of `kind` for `boss` (for BRIDGE: `boss` -> `other`),
# best first. Null entries and duplicates of an id already listed are skipped,
# so a pool that repeats a storylet does not double its chance.
static func candidates(pool: Array, kind: Storylet.Kind, world: WorldState, boss: StringName, other: StringName = &"") -> Array[Storylet]:
	var found: Array[Storylet] = []
	if world == null:
		return found
	var ids: Dictionary = {}
	for entry: Variant in pool:
		var storylet: Storylet = entry as Storylet
		if storylet == null or storylet.kind != kind or ids.has(storylet.id):
			continue
		if storylet.is_eligible(world, boss, other):
			ids[storylet.id] = true
			found.append(storylet)
	# Insertion sort keeps pool order among equals (sort_custom is not stable).
	var ordered: Array[Storylet] = []
	for storylet: Storylet in found:
		var at: int = ordered.size()
		while at > 0 and _ranks_above(storylet, ordered[at - 1]):
			at -= 1
		ordered.insert(at, storylet)
	return ordered


# The storylet to show, or null when none is eligible.
static func select(pool: Array, kind: Storylet.Kind, world: WorldState, rng: DeterministicRng, boss: StringName, other: StringName = &"") -> Storylet:
	var ordered: Array[Storylet] = candidates(pool, kind, world, boss, other)
	if ordered.is_empty():
		return null
	var tied: int = 1
	while tied < ordered.size() and not _ranks_above(ordered[0], ordered[tied]):
		tied += 1
	if tied == 1 or rng == null:
		return ordered[0]
	return ordered[rng.int_range(0, tied - 1)]


# True when `a` comes strictly before `b`.
static func _ranks_above(a: Storylet, b: Storylet) -> bool:
	if a.priority != b.priority:
		return a.priority > b.priority
	var a_salience: int = a.effective_salience()
	var b_salience: int = b.effective_salience()
	if a_salience != b_salience:
		return a_salience > b_salience
	return a.specificity() > b.specificity()
