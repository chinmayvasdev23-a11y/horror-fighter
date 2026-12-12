extends TestCase

var world: WorldState = WorldState.new()


func before_each() -> void:
	world = WorldState.new()
	world.start_run(13, 1)
	world.set_boss_tags(&"widow", PackedStringArray(["water", "mirror", "grief"]))
	world.set_boss_tags(&"drowned", PackedStringArray(["water", "grief"]))
	world.set_boss_tags(&"glass", PackedStringArray(["mirror"]))
	world.set_boss_tags(&"crawler", PackedStringArray(["rot"]))


func _sequence(id: StringName = &"seq") -> CinematicSequence:
	var sequence: CinematicSequence = CinematicSequence.new()
	sequence.sequence_id = id
	return sequence


func _storylet(id: StringName, kind: Storylet.Kind, from_boss: StringName = &"", to_boss: StringName = &"", requirements: Array = []) -> Storylet:
	var storylet: Storylet = Storylet.new()
	storylet.id = id
	storylet.kind = kind
	storylet.sequence = _sequence(id)
	if kind == Storylet.Kind.BRIDGE:
		storylet.from_boss = from_boss
		storylet.to_boss = to_boss
	elif from_boss != &"":
		var bosses: Array[StringName] = [from_boss]
		storylet.boss_ids = bosses
	var typed: Array[Predicate] = []
	for requirement: Variant in requirements:
		typed.append(requirement as Predicate)
	storylet.requirements = typed
	return storylet


func _template(id: StringName, tags: Array, strength: float = 1.0, relation: StringName = &"") -> BridgeTemplate:
	var template: BridgeTemplate = BridgeTemplate.new()
	template.id = id
	template.relation = relation
	template.required_tags = PackedStringArray(tags)
	template.strength = strength
	template.sequence = _sequence(id)
	return template


func _ids(list: Array[BossCandidate]) -> Array:
	var ids: Array = []
	for candidate: BossCandidate in list:
		ids.append(candidate.boss_id)
	return ids


func _remaining(list: Array) -> Array[StringName]:
	var typed: Array[StringName] = []
	for boss: Variant in list:
		typed.append(StringName(str(boss)))
	return typed


# --- Composition ----------------------------------------------------------------

func test_compose_fills_resolution_bridge_and_intro() -> void:
	world.finish_boss(&"widow", &"spared", true)
	var pool: Array = [
		_storylet(&"widow_spared", Storylet.Kind.RESOLUTION, &"widow", &"", [Predicate.boss_outcome(&"widow", &"spared")]),
		_storylet(&"widow_killed", Storylet.Kind.RESOLUTION, &"widow", &"", [Predicate.boss_outcome(&"widow", &"killed")]),
		_storylet(&"widow_to_glass", Storylet.Kind.BRIDGE, &"widow", &"glass"),
		_storylet(&"glass_intro", Storylet.Kind.INTRO, &"glass"),
	]
	var director: TransitionDirector = TransitionDirector.new(pool, [_template(&"any", [])])
	var plan: TransitionPlan = director.compose(world, &"widow", &"glass", DeterministicRng.new(7))
	assert_eq(plan.outcome, &"spared")
	assert_eq(plan.resolution.id, &"widow_spared", "the resolution follows the outcome")
	assert_eq(plan.bridge.id, &"widow_to_glass")
	assert_null(plan.template, "a bespoke bridge replaces the template")
	assert_eq(plan.intro.id, &"glass_intro")
	assert_eq(plan.sequences().size(), 3)
	assert_eq(str(plan.storylet_ids()), str([&"widow_spared", &"widow_to_glass", &"glass_intro"]))


func test_first_fight_has_only_an_intro() -> void:
	var pool: Array = [
		_storylet(&"any_resolution", Storylet.Kind.RESOLUTION),
		_storylet(&"any_bridge", Storylet.Kind.BRIDGE),
		_storylet(&"glass_intro", Storylet.Kind.INTRO, &"glass"),
	]
	var director: TransitionDirector = TransitionDirector.new(pool, [_template(&"any", [])])
	var plan: TransitionPlan = director.compose(world, &"", &"glass", null)
	assert_null(plan.resolution)
	assert_null(plan.bridge)
	assert_null(plan.template)
	assert_eq(plan.intro.id, &"glass_intro")


func test_bespoke_bridge_beats_a_more_salient_general_one() -> void:
	# The S5.3 review note: salience must not let a general bridge win over one
	# written for the pair.
	var pool: Array = [
		_storylet(&"general", Storylet.Kind.BRIDGE, &"", &"", [Predicate.playthrough_at_least(1), Predicate.progress_at_least(0.0)]),
		_storylet(&"from_widow", Storylet.Kind.BRIDGE, &"widow", &"", [Predicate.playthrough_at_least(1)]),
		_storylet(&"pair", Storylet.Kind.BRIDGE, &"widow", &"drowned"),
	]
	var director: TransitionDirector = TransitionDirector.new(pool)
	assert_eq(director.select_bridge(world, &"widow", &"drowned", null).id, &"pair")
	assert_eq(director.select_bridge(world, &"widow", &"glass", null).id, &"from_widow", "one named side beats none")
	assert_eq(director.select_bridge(world, &"glass", &"widow", null).id, &"general")


func test_priority_tier_still_ranks_first() -> void:
	var urgent: Storylet = _storylet(&"urgent", Storylet.Kind.BRIDGE)
	urgent.priority = 5
	var director: TransitionDirector = TransitionDirector.new([_storylet(&"pair", Storylet.Kind.BRIDGE, &"widow", &"drowned"), urgent])
	assert_eq(director.select_bridge(world, &"widow", &"drowned", null).id, &"urgent")


func test_template_by_shared_tags_when_no_bridge() -> void:
	var templates: Array = [
		_template(&"fallback", []),
		_template(&"tide", ["water"], 1.0, &"contamination"),
		_template(&"mourning", ["water", "grief"], 2.0, &"shared_victim"),
		_template(&"reflection", ["mirror"], 3.0, &"mirror"),
	]
	var director: TransitionDirector = TransitionDirector.new([], templates)
	director.boss_names[&"widow"] = "boss.widow.name"
	var plan: TransitionPlan = director.compose(world, &"widow", &"drowned", DeterministicRng.new(1))
	assert_null(plan.bridge)
	assert_eq(plan.template.id, &"mourning", "the template naming more shared tags wins")
	assert_eq(plan.fill["from_name"], "boss.widow.name")
	assert_eq(plan.fill["to_name"], "drowned", "no name key: the id")
	assert_eq(plan.fill["shared"], "water")
	assert_eq(plan.fill["relation"], "shared_victim")
	assert_eq(director.select_template(world, &"widow", &"glass", null).id, &"reflection")
	assert_eq(director.select_template(world, &"widow", &"crawler", null).id, &"fallback", "nothing shared: the fallback")
	var no_fallback: TransitionDirector = TransitionDirector.new([], [_template(&"tide", ["water"])])
	assert_null(no_fallback.select_template(world, &"widow", &"crawler", null))


func test_template_tie_is_a_seeded_pick() -> void:
	var templates: Array = [_template(&"a", ["water"]), _template(&"b", ["water"]), _template(&"c", ["water"])]
	var director: TransitionDirector = TransitionDirector.new([], templates)
	var picks: Dictionary = {}
	for seed_value: int in 40:
		picks[director.select_template(world, &"widow", &"drowned", DeterministicRng.new(seed_value)).id] = true
	assert_eq(picks.size(), 3, "every tied template can be picked")
	var first: BridgeTemplate = director.select_template(world, &"widow", &"drowned", DeterministicRng.new(9))
	var again: BridgeTemplate = director.select_template(world, &"widow", &"drowned", DeterministicRng.new(9))
	assert_eq(first.id, again.id, "same seed, same pick")


func test_mark_shown_records_storylets_template_and_pair() -> void:
	var resolution: Storylet = _storylet(&"widow_done", Storylet.Kind.RESOLUTION, &"widow")
	resolution.effects.append(StoryletEffect.set_flag(&"widow_mourned"))
	var director: TransitionDirector = TransitionDirector.new([resolution], [_template(&"tide", ["water"])])
	var plan: TransitionPlan = director.compose(world, &"widow", &"drowned", null)
	plan.mark_shown(world)
	assert_true(world.codex_seen(resolution.seen_key()))
	assert_true(world.has_flag(&"widow_mourned"))
	assert_true(world.codex_seen(&"bridge:tide"))
	assert_true(world.codex_seen(WorldState.pair_key(&"widow", &"drowned")))
	var again: TransitionPlan = director.compose(world, &"widow", &"drowned", null)
	assert_null(again.resolution, "a once-per-run resolution does not play twice")


# --- Candidates -------------------------------------------------------------------

func test_candidates_rank_by_relation_and_unseen_pairs() -> void:
	var director: TransitionDirector = TransitionDirector.new([], [_template(&"reflection", ["mirror"], 0.5)])
	director.noise_amount = 0.0
	director.choice_count = 2
	var offered: Array[BossCandidate] = director.candidates(world, &"widow", _remaining([&"crawler", &"glass", &"drowned"]), null, 1)
	assert_eq(_ids(offered), [&"drowned", &"glass"], "two shared tags beat one tag and a template")
	assert_almost(offered[0].relation, 2.0)
	assert_almost(offered[1].relation, 1.5)
	assert_almost(offered[0].unseen_bonus, 1.5)
	assert_eq(offered[0].clue_tag, "water")
	world.mark_codex_seen(WorldState.pair_key(&"widow", &"drowned"))
	director.unseen_pair_bonus = 1.0
	offered = director.candidates(world, &"widow", _remaining([&"crawler", &"glass", &"drowned"]), null, 1)
	assert_eq(_ids(offered), [&"glass", &"drowned"], "an unseen pair is favoured")
	assert_almost(offered[1].unseen_bonus, 0.0)


func test_candidates_follow_pacing_tiers() -> void:
	var director: TransitionDirector = TransitionDirector.new()
	director.noise_amount = 0.0
	director.unseen_pair_bonus = 0.0
	director.tag_weight = 0.0
	director.boss_tiers = {&"crawler": 0, &"glass": 1, &"drowned": 2}
	var early: Array[BossCandidate] = director.candidates(world, &"widow", _remaining([&"drowned", &"glass", &"crawler"]), null, 0)
	assert_eq(early[0].boss_id, &"crawler")
	var late: Array[BossCandidate] = director.candidates(world, &"widow", _remaining([&"crawler", &"glass", &"drowned"]), null, 12)
	assert_eq(late[0].boss_id, &"drowned")
	assert_almost(director.desired_tier(world, 6), 1.0)


func test_set_pieces_are_forced_and_held_back() -> void:
	var director: TransitionDirector = TransitionDirector.new()
	director.set_pieces = {6: &"glass"}
	var before: Array[BossCandidate] = director.candidates(world, &"widow", _remaining([&"glass", &"drowned", &"crawler"]), DeterministicRng.new(3), 5)
	assert_false(_ids(before).has(&"glass"), "a later set piece is not offered early")
	var at: Array[BossCandidate] = director.candidates(world, &"widow", _remaining([&"glass", &"drowned", &"crawler"]), DeterministicRng.new(3), 6)
	assert_eq(_ids(at), [&"glass"])
	assert_true(at[0].forced)
	var gone: Array[BossCandidate] = director.candidates(world, &"widow", _remaining([&"drowned", &"crawler"]), DeterministicRng.new(3), 6)
	assert_eq(gone.size(), 2, "a set piece already met frees its slot")


func test_candidates_are_seeded_and_skip_bad_entries() -> void:
	var director: TransitionDirector = TransitionDirector.new()
	director.noise_amount = 5.0
	var pool: Array[StringName] = _remaining([&"crawler", &"glass", &"drowned", &"widow", &"glass", &""])
	var a: Array[BossCandidate] = director.candidates(world, &"widow", pool, DeterministicRng.new(42), 2)
	var b: Array[BossCandidate] = director.candidates(world, &"widow", pool, DeterministicRng.new(42), 2)
	assert_eq(_ids(a), _ids(b), "same seed, same choices")
	assert_eq(a.size(), 3)
	assert_false(_ids(a).has(&"widow"), "never the boss just fought")
	var orders: Dictionary = {}
	for seed_value: int in 30:
		orders[str(_ids(director.candidates(world, &"widow", pool, DeterministicRng.new(seed_value), 2)))] = true
	assert_gt(float(orders.size()), 1.0, "noise varies the offer between seeds")


func test_register_boss_sets_tags_names_and_tier() -> void:
	var definition: BossDefinition = BossDefinition.new()
	definition.boss_id = &"lantern"
	definition.display_name_key = "boss.lantern.name"
	definition.tags = PackedStringArray(["water", "light"])
	var director: TransitionDirector = TransitionDirector.new()
	director.register_boss(world, definition, 2)
	assert_eq(world.shared_tags(&"lantern", &"drowned"), PackedStringArray(["water"]))
	assert_eq(director.boss_names[&"lantern"], "boss.lantern.name")
	assert_eq(director.boss_tiers[&"lantern"], 2)


func test_template_validate() -> void:
	assert_empty(_template(&"tide", ["water"]).validate())
	var bad: BridgeTemplate = BridgeTemplate.new()
	bad.required_tags = PackedStringArray([""])
	bad.strength = -1.0
	var errors: PackedStringArray = bad.validate()
	assert_eq(errors.size(), 4, "id, strength, empty tag, no sequence: %s" % [errors])
