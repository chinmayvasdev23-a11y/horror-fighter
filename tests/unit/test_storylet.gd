extends TestCase

var world: WorldState = WorldState.new()


func before_each() -> void:
	world = WorldState.new()
	world.start_run(13, 1)


func _sequence() -> CinematicSequence:
	var sequence: CinematicSequence = CinematicSequence.new()
	sequence.sequence_id = &"seq"
	return sequence


func _storylet(id: StringName, kind: Storylet.Kind = Storylet.Kind.INTERSTITIAL, requirements: Array = []) -> Storylet:
	var storylet: Storylet = Storylet.new()
	storylet.id = id
	storylet.kind = kind
	storylet.sequence = _sequence()
	var typed: Array[Predicate] = []
	for requirement: Variant in requirements:
		typed.append(requirement as Predicate)
	storylet.requirements = typed
	return storylet


func _bosses(list: Array) -> Array[StringName]:
	var typed: Array[StringName] = []
	for boss: Variant in list:
		typed.append(boss as StringName)
	return typed


func _ids(list: Array[Storylet]) -> Array:
	var ids: Array = []
	for storylet: Storylet in list:
		ids.append(storylet.id)
	return ids


# --- Effects ------------------------------------------------------------------

func test_effects_change_the_world() -> void:
	assert_true(StoryletEffect.set_flag(&"met_keeper").apply(world))
	assert_true(world.has_flag(&"met_keeper"))
	assert_true(StoryletEffect.clear_flag(&"met_keeper").apply(world))
	assert_false(world.has_flag(&"met_keeper"))
	assert_true(StoryletEffect.set_var(&"doors", 3.0).apply(world))
	assert_eq(world.run_vars[&"doors"], 3, "a whole number is stored as an int")
	assert_true(StoryletEffect.add_var(&"doors", 2.0).apply(world))
	assert_almost(world.var_value(&"doors"), 5.0)
	assert_true(StoryletEffect.add_var(&"dread", 1.5, WorldState.Scope.PROFILE).apply(world))
	assert_almost(world.var_value(&"dread"), 1.5)
	assert_true(world.profile_vars.has(&"dread"))
	assert_true(StoryletEffect.mark_codex(&"keeper_name").apply(world))
	assert_true(world.codex_seen(&"keeper_name"))


func test_bad_effects_change_nothing_and_fail_validation() -> void:
	var nameless: StoryletEffect = StoryletEffect.set_flag(&"")
	assert_false(nameless.apply(world))
	assert_not_empty(nameless.validate())
	assert_false(StoryletEffect.set_flag(&"x").apply(null))
	var infinite: StoryletEffect = StoryletEffect.set_var(&"x", INF)
	assert_not_empty(infinite.validate())
	assert_empty(StoryletEffect.add_var(&"x", -1.0).validate())


# --- One storylet ---------------------------------------------------------------

func test_applies_to_bosses_and_pairs() -> void:
	var any: Storylet = _storylet(&"any", Storylet.Kind.INTRO)
	assert_true(any.applies_to(&"giant"))
	assert_eq(any.specificity(), 0)
	var giant_only: Storylet = _storylet(&"giant_intro", Storylet.Kind.INTRO)
	giant_only.boss_ids = _bosses([&"giant"])
	assert_true(giant_only.applies_to(&"giant"))
	assert_false(giant_only.applies_to(&"duelist"))
	assert_eq(giant_only.specificity(), 1)
	var bridge: Storylet = _storylet(&"giant_to_duelist", Storylet.Kind.BRIDGE)
	bridge.from_boss = &"giant"
	bridge.to_boss = &"duelist"
	assert_true(bridge.applies_to(&"giant", &"duelist"))
	assert_false(bridge.applies_to(&"duelist", &"giant"), "a bridge has a direction")
	assert_eq(bridge.specificity(), 2)
	var from_giant: Storylet = _storylet(&"from_giant", Storylet.Kind.BRIDGE)
	from_giant.from_boss = &"giant"
	assert_true(from_giant.applies_to(&"giant", &"crawler"))
	assert_false(from_giant.applies_to(&"crawler", &"giant"))
	assert_eq(from_giant.specificity(), 1)


func test_salience_defaults_to_requirement_count() -> void:
	var plain: Storylet = _storylet(&"plain")
	assert_eq(plain.effective_salience(), 0)
	var parts: Array[Predicate] = [Predicate.flag(&"a"), Predicate.flag(&"b")]
	var specific: Storylet = _storylet(&"specific", Storylet.Kind.INTERSTITIAL, [Predicate.all_of(parts), Predicate.playthrough_at_least(2)])
	assert_eq(specific.effective_salience(), 4, "ALL(a, b) counts 3, the playthrough test 1")
	specific.salience = 1
	assert_eq(specific.effective_salience(), 1, "an authored salience wins")


func test_requirements_must_all_hold() -> void:
	var storylet: Storylet = _storylet(&"needs_two", Storylet.Kind.INTERSTITIAL, [Predicate.flag(&"a"), Predicate.flag(&"b")])
	assert_false(storylet.requirements_met(world))
	world.set_flag(&"a")
	assert_false(storylet.requirements_met(world))
	world.set_flag(&"b")
	assert_true(storylet.requirements_met(world))
	assert_false(storylet.requirements_met(null))


func test_repeat_policies() -> void:
	var once_ever: Storylet = _storylet(&"first_door")
	once_ever.repeat = Storylet.Repeat.ONCE_EVER
	var once_per_run: Storylet = _storylet(&"hallway")
	var always: Storylet = _storylet(&"breath")
	always.repeat = Storylet.Repeat.ALWAYS
	for storylet: Storylet in [once_ever, once_per_run, always]:
		assert_true(storylet.can_repeat(world))
		storylet.mark_shown(world)
	assert_false(once_ever.can_repeat(world))
	assert_false(once_per_run.can_repeat(world))
	assert_true(always.can_repeat(world))
	world.start_run(13, 2)
	assert_false(once_ever.can_repeat(world), "once ever survives a new run (codex)")
	assert_true(once_per_run.can_repeat(world), "once per run comes back next run")
	assert_true(world.codex_seen(&"storylet:hallway"), "every storylet shown is in the codex")


func test_mark_shown_applies_effects_in_order() -> void:
	var storylet: Storylet = _storylet(&"count")
	var effects: Array[StoryletEffect] = [StoryletEffect.set_var(&"n", 2.0), StoryletEffect.add_var(&"n", 3.0), StoryletEffect.set_flag(&"done")]
	storylet.effects = effects
	storylet.mark_shown(world)
	assert_almost(world.var_value(&"n"), 5.0)
	assert_true(world.has_flag(&"done"))


func test_validate() -> void:
	var good: Storylet = _storylet(&"good", Storylet.Kind.INTERSTITIAL, [Predicate.flag(&"a")])
	assert_empty(good.validate())
	var nameless: Storylet = _storylet(&"")
	assert_not_empty(nameless.validate())
	var long_id: Storylet = _storylet(StringName("x".repeat(60)))
	assert_not_empty(long_id.validate(), "the seen key would pass the name limit")
	var bridge_with_list: Storylet = _storylet(&"b1", Storylet.Kind.BRIDGE)
	bridge_with_list.boss_ids = _bosses([&"giant"])
	assert_not_empty(bridge_with_list.validate())
	var self_bridge: Storylet = _storylet(&"b2", Storylet.Kind.BRIDGE)
	self_bridge.from_boss = &"giant"
	self_bridge.to_boss = &"giant"
	assert_not_empty(self_bridge.validate())
	var intro_with_pair: Storylet = _storylet(&"i1", Storylet.Kind.INTRO)
	intro_with_pair.to_boss = &"giant"
	assert_not_empty(intro_with_pair.validate())
	var no_sequence: Storylet = _storylet(&"empty")
	no_sequence.sequence = null
	assert_not_empty(no_sequence.validate())
	var bad_requirement: Storylet = _storylet(&"bad_req", Storylet.Kind.INTERSTITIAL, [Predicate.flag(&"")])
	assert_not_empty(bad_requirement.validate())
	var bad_effect: Storylet = _storylet(&"bad_effect")
	var effects: Array[StoryletEffect] = [StoryletEffect.set_flag(&"")]
	bad_effect.effects = effects
	assert_not_empty(bad_effect.validate())
	var low_salience: Storylet = _storylet(&"low")
	low_salience.salience = -2
	assert_not_empty(low_salience.validate())


# --- Selection ------------------------------------------------------------------

func test_selection_filters_kind_bosses_repeat_and_requirements() -> void:
	var intro_any: Storylet = _storylet(&"intro_any", Storylet.Kind.INTRO)
	var intro_duelist: Storylet = _storylet(&"intro_duelist", Storylet.Kind.INTRO)
	intro_duelist.boss_ids = _bosses([&"duelist"])
	var intro_locked: Storylet = _storylet(&"intro_locked", Storylet.Kind.INTRO, [Predicate.flag(&"key")])
	var resolution: Storylet = _storylet(&"resolution", Storylet.Kind.RESOLUTION)
	var pool: Array = [intro_any, intro_duelist, intro_locked, resolution, null]
	assert_eq(_ids(StoryletSelector.candidates(pool, Storylet.Kind.INTRO, world, &"giant")), [&"intro_any"])
	world.set_flag(&"key")
	assert_eq(_ids(StoryletSelector.candidates(pool, Storylet.Kind.INTRO, world, &"giant")), [&"intro_locked", &"intro_any"], "one requirement beats none")
	intro_locked.mark_shown(world)
	assert_eq(_ids(StoryletSelector.candidates(pool, Storylet.Kind.INTRO, world, &"giant")), [&"intro_any"], "shown this run")
	assert_empty(StoryletSelector.candidates(pool, Storylet.Kind.ENDING, world, &"giant"))
	assert_null(StoryletSelector.select(pool, Storylet.Kind.ENDING, world, null, &"giant"))
	assert_empty(StoryletSelector.candidates(pool, Storylet.Kind.INTRO, null, &"giant"))


func test_priority_beats_salience_beats_specificity() -> void:
	var specific: Storylet = _storylet(&"specific", Storylet.Kind.INTRO)
	specific.boss_ids = _bosses([&"giant"])
	var salient: Storylet = _storylet(&"salient", Storylet.Kind.INTRO, [Predicate.playthrough_at_least(1)])
	var urgent: Storylet = _storylet(&"urgent", Storylet.Kind.INTRO)
	urgent.priority = 1
	var general: Storylet = _storylet(&"general", Storylet.Kind.INTRO)
	var pool: Array = [general, specific, salient, urgent]
	assert_eq(_ids(StoryletSelector.candidates(pool, Storylet.Kind.INTRO, world, &"giant")), [&"urgent", &"salient", &"specific", &"general"])
	assert_eq(StoryletSelector.select(pool, Storylet.Kind.INTRO, world, DeterministicRng.new(7), &"giant").id, &"urgent")


func test_bespoke_bridge_beats_general_bridge() -> void:
	var general: Storylet = _storylet(&"any_bridge", Storylet.Kind.BRIDGE)
	var from_giant: Storylet = _storylet(&"from_giant", Storylet.Kind.BRIDGE)
	from_giant.from_boss = &"giant"
	var bespoke: Storylet = _storylet(&"giant_duelist", Storylet.Kind.BRIDGE)
	bespoke.from_boss = &"giant"
	bespoke.to_boss = &"duelist"
	var pool: Array = [general, from_giant, bespoke]
	assert_eq(StoryletSelector.select(pool, Storylet.Kind.BRIDGE, world, null, &"giant", &"duelist").id, &"giant_duelist")
	assert_eq(StoryletSelector.select(pool, Storylet.Kind.BRIDGE, world, null, &"giant", &"crawler").id, &"from_giant")
	assert_eq(StoryletSelector.select(pool, Storylet.Kind.BRIDGE, world, null, &"duelist", &"giant").id, &"any_bridge")


func test_ties_are_seeded_and_cover_every_tied_storylet() -> void:
	var pool: Array = [_storylet(&"a"), _storylet(&"b"), _storylet(&"c")]
	var loser: Storylet = _storylet(&"never")
	loser.priority = -1
	pool.append(loser)
	var picks: Dictionary = {}
	for seed_value: int in 64:
		var first: Storylet = StoryletSelector.select(pool, Storylet.Kind.INTERSTITIAL, world, DeterministicRng.new(seed_value), &"giant")
		var again: Storylet = StoryletSelector.select(pool, Storylet.Kind.INTERSTITIAL, world, DeterministicRng.new(seed_value), &"giant")
		assert_eq(first.id, again.id, "same seed, same pick")
		picks[first.id] = true
	assert_eq(picks.size(), 3, "every tied storylet can be picked")
	assert_false(picks.has(&"never"))
	assert_eq(StoryletSelector.select(pool, Storylet.Kind.INTERSTITIAL, world, null, &"giant").id, &"a", "no generator: pool order")


func test_duplicate_ids_count_once() -> void:
	var a: Storylet = _storylet(&"a")
	var b: Storylet = _storylet(&"b")
	var pool: Array = [a, a, a, b]
	assert_eq(_ids(StoryletSelector.candidates(pool, Storylet.Kind.INTERSTITIAL, world, &"giant")), [&"a", &"b"])
