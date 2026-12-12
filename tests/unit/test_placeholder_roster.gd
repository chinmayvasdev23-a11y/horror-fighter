extends TestCase
# S5.10: the thirty placeholder boss stubs of a run.


func test_there_are_enough_stubs_for_the_longest_run() -> void:
	var ids: Array[StringName] = PlaceholderRoster.ids()
	assert_eq(ids.size(), 30)
	assert_gt(float(ids.size()), float(RunConfig.new().minimum_roster()) - 0.5)
	assert_false(PlaceholderRoster.has(&"stub_31"))
	assert_null(PlaceholderRoster.boss(&"stub_31"))
	assert_null(PlaceholderRoster.encounter(&""))


func test_names_tag_pairs_and_looks_tell_the_stubs_apart() -> void:
	var names: Dictionary = {}
	var pairs: Dictionary = {}
	var looks: Dictionary = {}
	var per_body_tier: Dictionary = {}
	for id: StringName in PlaceholderRoster.ids():
		names[tr(PlaceholderRoster.name_key(id))] = true
		assert_ne(tr(PlaceholderRoster.name_key(id)), PlaceholderRoster.name_key(id), "%s has an English name" % id)
		var tags: PackedStringArray = PlaceholderRoster.tags_of(id)
		assert_eq(tags.size(), 2)
		assert_ne(tags[0], tags[1])
		var sorted: Array[String] = [tags[0], tags[1]]
		sorted.sort()
		pairs["%s %s" % sorted] = true
		for tag: String in tags:
			assert_ne(StoryFacts.tag_text(tag), "TAG_" + tag.to_upper(), "%s has English text" % tag)
		looks["%d %d" % [PlaceholderRoster.body_of(id), PlaceholderRoster.variant_of(id)]] = true
		var key: String = "%d %d" % [PlaceholderRoster.body_of(id), PlaceholderRoster.tier_of(id)]
		per_body_tier[key] = int(per_body_tier.get(key, 0)) + 1
		assert_lt(float(String(WorldState.pair_key(id, id)).length()), float(WorldState.MAX_NAME_LENGTH))
	assert_eq(names.size(), 30, "thirty names")
	assert_eq(pairs.size(), 30, "no two share both motifs, so a clue names one stub")
	assert_eq(looks.size(), 30, "no two share body and colour")
	assert_eq(per_body_tier.size(), 15)
	for key: String in per_body_tier:
		assert_eq(per_body_tier[key], 2, "two of each body in each tier (%s)" % key)


func test_every_stub_and_its_encounter_validate() -> void:
	var roster: Dictionary = {}
	for id: StringName in PlaceholderRoster.ids():
		roster[id] = PlaceholderRoster.boss(id)
	for id: StringName in PlaceholderRoster.ids():
		var boss: BossDefinition = roster[id]
		assert_eq(boss.boss_id, id)
		assert_empty(boss.validate(), "%s" % id)
		var fight: EncounterDefinition = PlaceholderRoster.encounter(id)
		assert_eq(fight.encounter_id, id)
		assert_empty(fight.validate(), "%s's encounter" % id)
		for actor: EncounterActorDef in fight.actors:
			assert_eq(actor.boss_id, id)


func test_tiers_and_speeds_change_the_bodys_stats() -> void:
	var early: BossDefinition = PlaceholderRoster.boss(&"stub_01")
	var late: BossDefinition = PlaceholderRoster.boss(&"stub_11")
	var base: BossDefinition = PlaceholderBosses.duelist()
	assert_eq(PlaceholderRoster.tier_of(&"stub_01"), 0)
	assert_eq(PlaceholderRoster.tier_of(&"stub_11"), 2)
	assert_almost(early.stats.max_hp, roundf(base.stats.max_hp * 0.85))
	assert_almost(late.stats.max_hp, roundf(base.stats.max_hp * 1.15))
	assert_almost(late.walk_speed, base.walk_speed * 1.08)
	assert_almost(early.walk_speed, base.walk_speed)
	# A second build is not scaled twice.
	assert_almost(PlaceholderRoster.boss(&"stub_01").stats.max_hp, early.stats.max_hp)
