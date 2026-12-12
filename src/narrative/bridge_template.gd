class_name BridgeTemplate
extends Resource
# A bridge written once for any two bosses that share something (technical
# design §11.2, D-53). The transition director uses one when no bespoke BRIDGE
# storylet is eligible for the pair A -> B.
#
#   relation       what links the two (F8 names the types: shared victim,
#                  shared object, cause and effect, mirror, predator and prey,
#                  contamination); kept for the codex and for scoring;
#   required_tags  tags both bosses must carry (all of them); empty makes a
#                  fallback that fits any pair;
#   strength       how strongly the relation pulls A towards B when the
#                  director scores next-boss candidates;
#   requirements   further predicates that must hold (as for storylets);
#   sequence       what is shown. Its text keys may use the placeholders
#                  {from_name}, {to_name}, {shared} and {relation}; the
#                  presenter fills them with `tr(key).format(plan.fill)`.
#
# Among the templates that fit, more required tags win, then higher strength,
# then a seeded pick.

const SEEN_PREFIX: String = "bridge:"

@export var id: StringName = &""
@export var relation: StringName = &""
@export var required_tags: PackedStringArray = PackedStringArray()
@export var strength: float = 1.0
@export var requirements: Array[Predicate] = []
@export var sequence: CinematicSequence = null


func seen_key() -> StringName:
	return StringName(SEEN_PREFIX + String(id))


# Whether the template fits the pair A -> B now.
func fits(world: WorldState, from_boss: StringName, to_boss: StringName) -> bool:
	if world == null or from_boss == &"" or to_boss == &"" or from_boss == to_boss:
		return false
	var shared: PackedStringArray = world.shared_tags(from_boss, to_boss)
	for tag: String in required_tags:
		if not shared.has(tag):
			return false
	for requirement: Predicate in requirements:
		if requirement == null or not requirement.evaluate(world):
			return false
	return true


func specificity() -> int:
	return required_tags.size()


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var label: String = "bridge template %s" % id
	if id == &"" or (SEEN_PREFIX + String(id)).length() > WorldState.MAX_NAME_LENGTH:
		errors.append("%s needs an id of 1 to %d characters" % [label, WorldState.MAX_NAME_LENGTH - SEEN_PREFIX.length()])
	if strength < 0.0:
		errors.append("%s has a negative strength" % label)
	for tag: String in required_tags:
		if tag == "":
			errors.append("%s has an empty required tag" % label)
	for requirement: Predicate in requirements:
		if requirement == null:
			errors.append("%s has an empty requirement" % label)
			continue
		for problem: String in requirement.validate():
			errors.append("%s requirement: %s" % [label, problem])
	if sequence == null:
		errors.append("%s has no sequence" % label)
	else:
		for problem: String in sequence.validate():
			errors.append("%s sequence: %s" % [label, problem])
	return errors
