class_name TransitionDirector
extends RefCounted
# Composes what is shown between two fights and offers the next boss
# (technical design §11.2, D-53). Pure rules over the storylet and template
# pools, a `WorldState` and the run's `DeterministicRng`, so the same seed
# gives the same story. The story stage (S5.10) plays the plan, emits
# `EventBus.transition_started` and `storylet_played`, then calls
# `TransitionPlan.mark_shown`.
#
# compose(A -> B):
#   resolution  RESOLUTION storylet for A (its requirements read A's outcome
#               with BOSS_OUTCOME); none on the first fight of a run;
#   bridge      a BRIDGE storylet if one is eligible, else the best fitting
#               `BridgeTemplate`, else nothing. Among bridge storylets the
#               highest priority tier wins, then the one naming more of the
#               pair (bespoke A -> B beats A -> any beats any -> any), then
#               the selector's usual order (salience, seeded pick);
#   intro       INTRO storylet for B.
#
# candidates(A, remaining):
#   score = relation strength (shared tags, plus the strongest fitting
#           template that names tags)
#         + unseen-pair bonus (the codex has not seen A -> B)
#         - pacing penalty (distance from the tier this point of the run wants)
#         + seeded noise;
#   a set piece fixed at this fight index is the only candidate, and set
#   pieces fixed later are held back. The best `choice_count` are offered.

var storylets: Array = []
var templates: Array = []
# boss id -> display name translation key (for template text).
var boss_names: Dictionary = {}
# boss id -> pacing tier (0 = early). Empty: no pacing.
var boss_tiers: Dictionary = {}
# fight index (0 = first fight of the run) -> boss id.
var set_pieces: Dictionary = {}

var choice_count: int = 3
var tag_weight: float = 1.0
var unseen_pair_bonus: float = 1.5
var tier_weight: float = 1.0
var noise_amount: float = 0.5


func _init(storylet_pool: Array = [], template_pool: Array = []) -> void:
	storylets = storylet_pool
	templates = template_pool


# Tells the world and the director about a boss of the roster.
func register_boss(world: WorldState, definition: BossDefinition, tier: int = -1) -> void:
	if definition == null or definition.boss_id == &"":
		return
	if world != null:
		world.set_boss_tags(definition.boss_id, definition.tags)
	if definition.display_name_key != "":
		boss_names[definition.boss_id] = definition.display_name_key
	if tier >= 0:
		boss_tiers[definition.boss_id] = tier


# --- Composition --------------------------------------------------------------

func compose(world: WorldState, from_boss: StringName, to_boss: StringName, rng: DeterministicRng) -> TransitionPlan:
	var plan: TransitionPlan = TransitionPlan.new()
	plan.from_boss = from_boss
	plan.to_boss = to_boss
	if world == null:
		return plan
	if from_boss != &"":
		plan.outcome = world.outcome_of(from_boss)
		plan.resolution = StoryletSelector.select(storylets, Storylet.Kind.RESOLUTION, world, rng, from_boss)
	if from_boss != &"" and to_boss != &"":
		plan.bridge = select_bridge(world, from_boss, to_boss, rng)
		if plan.bridge == null:
			plan.template = select_template(world, from_boss, to_boss, rng)
	if to_boss != &"":
		plan.intro = StoryletSelector.select(storylets, Storylet.Kind.INTRO, world, rng, to_boss)
	plan.fill = _fill(world, from_boss, to_boss, plan.template)
	return plan


# The bridge storylet for A -> B: top priority tier, then the most bespoke,
# then the selector's order. Null when none is eligible.
func select_bridge(world: WorldState, from_boss: StringName, to_boss: StringName, rng: DeterministicRng) -> Storylet:
	var eligible: Array[Storylet] = StoryletSelector.candidates(storylets, Storylet.Kind.BRIDGE, world, from_boss, to_boss)
	if eligible.is_empty():
		return null
	var top_priority: int = eligible[0].priority
	var best_specificity: int = 0
	for storylet: Storylet in eligible:
		if storylet.priority == top_priority:
			best_specificity = maxi(best_specificity, storylet.specificity())
	var narrowed: Array = []
	for storylet: Storylet in eligible:
		if storylet.priority == top_priority and storylet.specificity() == best_specificity:
			narrowed.append(storylet)
	return StoryletSelector.select(narrowed, Storylet.Kind.BRIDGE, world, rng, from_boss, to_boss)


# The template for A -> B: more required tags first, then strength, then a
# seeded pick. Null when none fits.
func select_template(world: WorldState, from_boss: StringName, to_boss: StringName, rng: DeterministicRng) -> BridgeTemplate:
	var ordered: Array[BridgeTemplate] = _fitting_templates(world, from_boss, to_boss)
	if ordered.is_empty():
		return null
	var tied: int = 1
	while tied < ordered.size() and not _template_ranks_above(ordered[0], ordered[tied]):
		tied += 1
	if tied == 1 or rng == null:
		return ordered[0]
	return ordered[rng.int_range(0, tied - 1)]


# --- Next-boss candidates -------------------------------------------------------

# How strongly A leads to B: shared tags, plus the strongest fitting template
# that names tags (a fallback template says nothing about the pair).
func relation_strength(world: WorldState, from_boss: StringName, to_boss: StringName) -> float:
	if world == null or from_boss == &"" or to_boss == &"":
		return 0.0
	var strength: float = tag_weight * float(world.shared_tags(from_boss, to_boss).size())
	var best_template: float = 0.0
	for template: BridgeTemplate in _fitting_templates(world, from_boss, to_boss):
		if template.specificity() > 0:
			best_template = maxf(best_template, template.strength)
	return strength + best_template


# The next-boss choices after `from_boss` (empty on the first fight), best
# first. `remaining` lists the bosses not yet met this run; `fight_index` is
# the index of the fight being chosen (0 = first).
func candidates(world: WorldState, from_boss: StringName, remaining: Array, rng: DeterministicRng, fight_index: int) -> Array[BossCandidate]:
	var offered: Array[BossCandidate] = []
	if world == null:
		return offered
	var forced: StringName = StringName(str(set_pieces.get(fight_index, "")))
	if forced != &"" and remaining.has(forced):
		var only: BossCandidate = _score(world, from_boss, forced, null, fight_index)
		only.forced = true
		offered.append(only)
		return offered
	var reserved: Dictionary = {}
	for index: Variant in set_pieces:
		if int(index) > fight_index:
			reserved[StringName(str(set_pieces[index]))] = true
	var scored: Array[BossCandidate] = []
	var seen_ids: Dictionary = {}
	for entry: Variant in remaining:
		var boss: StringName = StringName(str(entry))
		if boss == &"" or boss == from_boss or reserved.has(boss) or seen_ids.has(boss):
			continue
		seen_ids[boss] = true
		var candidate: BossCandidate = _score(world, from_boss, boss, rng, fight_index)
		# Insertion sort keeps `remaining` order among equal scores.
		var at: int = scored.size()
		while at > 0 and candidate.score > scored[at - 1].score:
			at -= 1
		scored.insert(at, candidate)
	var count: int = mini(maxi(choice_count, 1), scored.size())
	for index: int in count:
		offered.append(scored[index])
	return offered


# The tier this point of the run wants: 0 at the first fight, the highest
# tier at the last.
func desired_tier(world: WorldState, fight_index: int) -> float:
	var top: int = 0
	for tier: Variant in boss_tiers.values():
		top = maxi(top, int(tier))
	if world == null or world.run_length <= 1 or top == 0:
		return 0.0
	return float(top) * clampf(float(fight_index) / float(world.run_length - 1), 0.0, 1.0)


# --- Helpers --------------------------------------------------------------------

func _score(world: WorldState, from_boss: StringName, boss: StringName, rng: DeterministicRng, fight_index: int) -> BossCandidate:
	var candidate: BossCandidate = BossCandidate.new()
	candidate.boss_id = boss
	candidate.relation = relation_strength(world, from_boss, boss)
	if from_boss != &"" and not world.codex_seen(WorldState.pair_key(from_boss, boss)):
		candidate.unseen_bonus = unseen_pair_bonus
	if boss_tiers.has(boss):
		var tier: int = int(boss_tiers[boss])
		candidate.pacing = -tier_weight * absf(float(tier) - desired_tier(world, fight_index))
	if rng != null and noise_amount > 0.0:
		candidate.noise = rng.float_range(0.0, noise_amount)
	candidate.score = candidate.relation + candidate.unseen_bonus + candidate.pacing + candidate.noise
	var shared: PackedStringArray = world.shared_tags(from_boss, boss) if from_boss != &"" else PackedStringArray()
	if not shared.is_empty():
		candidate.clue_tag = shared[0]
	else:
		var own: PackedStringArray = world.boss_tags(boss)
		candidate.clue_tag = own[0] if not own.is_empty() else ""
	return candidate


func _fitting_templates(world: WorldState, from_boss: StringName, to_boss: StringName) -> Array[BridgeTemplate]:
	var ordered: Array[BridgeTemplate] = []
	var ids: Dictionary = {}
	for entry: Variant in templates:
		var template: BridgeTemplate = entry as BridgeTemplate
		if template == null or ids.has(template.id) or not template.fits(world, from_boss, to_boss):
			continue
		ids[template.id] = true
		var at: int = ordered.size()
		while at > 0 and _template_ranks_above(template, ordered[at - 1]):
			at -= 1
		ordered.insert(at, template)
	return ordered


static func _template_ranks_above(a: BridgeTemplate, b: BridgeTemplate) -> bool:
	if a.specificity() != b.specificity():
		return a.specificity() > b.specificity()
	return a.strength > b.strength


# Values for the placeholders in template text. Names are translation keys
# (the boss id when the roster gave none); the presenter translates each
# value, then formats.
func _fill(world: WorldState, from_boss: StringName, to_boss: StringName, template: BridgeTemplate) -> Dictionary:
	var shared_tag: String = ""
	if from_boss != &"" and to_boss != &"":
		var shared: PackedStringArray = world.shared_tags(from_boss, to_boss)
		if template != null and not template.required_tags.is_empty():
			shared_tag = template.required_tags[0]
		elif not shared.is_empty():
			shared_tag = shared[0]
	return {
		"from_name": str(boss_names.get(from_boss, String(from_boss))),
		"to_name": str(boss_names.get(to_boss, String(to_boss))),
		"shared": shared_tag,
		"relation": String(template.relation) if template != null else "",
	}
